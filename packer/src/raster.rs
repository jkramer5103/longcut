//! Lokales Metergitter: Geometrien hineinmalen, GeoTIFFs abtasten, Summen über Quadrate.

use crate::osm::Bbox;
use rayon::prelude::*;
use std::{error::Error, fs::File, io::{BufReader, Read, Seek, SeekFrom}, path::Path};
use tiff::decoder::{Decoder, DecodingResult, Limits};
use tiff::tags::Tag;
use longcut_core::format::Node;

const M_PER_DEG: f64 = 111_195.0;

/// Gitter mit quadratischen Zellen; Zeile 0 liegt im Süden.
#[derive(Clone, Copy)]
pub struct Grid {
    pub w: usize,
    pub h: usize,
    south: f64,
    west: f64,
    /// Zellen je Grad.
    kx: f64,
    ky: f64,
}

pub type Xy = (f32, f32);

impl Grid {
    pub fn new(b: Bbox, margin_m: f64, cell_m: f64) -> Grid {
        let ky = M_PER_DEG / cell_m;
        let kx = ky * ((b[0] + b[2]) / 2.0).to_radians().cos();
        let (my, mx) = (margin_m / cell_m, margin_m / cell_m);
        Grid {
            w: ((b[3] - b[1]) * kx + 2.0 * mx).ceil() as usize,
            h: ((b[2] - b[0]) * ky + 2.0 * my).ceil() as usize,
            south: b[0] - my / ky,
            west: b[1] - mx / kx,
            kx,
            ky,
        }
    }
    /// Gleiche Fläche, `n`-fach feiner.
    pub fn finer(&self, n: usize) -> Grid {
        Grid { w: self.w * n, h: self.h * n, kx: self.kx * n as f64, ky: self.ky * n as f64, ..*self }
    }
    pub fn xy(&self, p: Node) -> Xy {
        (((p.lon as f64 * 1e-7 - self.west) * self.kx) as f32, ((p.lat as f64 * 1e-7 - self.south) * self.ky) as f32)
    }
    /// Breite und Länge der Stelle (x, y).
    pub fn latlon(&self, x: f64, y: f64) -> (f64, f64) {
        (self.south + y / self.ky, self.west + x / self.kx)
    }
    pub fn index(&self, x: f32, y: f32) -> Option<usize> {
        (x >= 0.0 && y >= 0.0 && x < self.w as f32 && y < self.h as f32).then(|| y as usize * self.w + x as usize)
    }

    /// Füllt Ringe nach der Gerade-Ungerade-Regel: `f(erste, letzte+1)` je Zeilenstück als Zellnummern.
    /// Löcher brauchen deshalb keine Sonderbehandlung.
    pub fn fill(&self, rings: &[Vec<Xy>], mut f: impl FnMut(usize, usize)) {
        let ys = rings.iter().flatten().map(|p| p.1);
        let lo = ys.clone().fold(f32::MAX, f32::min).max(0.0) as usize;
        let hi = (ys.fold(f32::MIN, f32::max).max(0.0).ceil() as usize).min(self.h);
        if lo >= hi {
            return;
        }
        let mut cross: Vec<Vec<f32>> = vec![vec![]; hi - lo];
        for r in rings {
            for (i, &a) in r.iter().enumerate() {
                let b = r[(i + 1) % r.len()];
                let (a, b) = if a.1 <= b.1 { (a, b) } else { (b, a) };
                let first = (a.1 - 0.5).ceil().max(lo as f32) as usize;
                let last = ((b.1 - 0.5).ceil().max(0.0) as usize).min(hi);
                for y in first..last {
                    cross[y - lo].push(a.0 + (y as f32 + 0.5 - a.1) / (b.1 - a.1) * (b.0 - a.0));
                }
            }
        }
        for (i, c) in cross.iter_mut().enumerate() {
            c.sort_unstable_by(f32::total_cmp);
            for s in c.chunks_exact(2) {
                let to = |v: f32| (v - 0.5).ceil().clamp(0.0, self.w as f32) as usize;
                let row = (lo + i) * self.w;
                if to(s[0]) < to(s[1]) {
                    f(row + to(s[0]), row + to(s[1]));
                }
            }
        }
    }

    /// Läuft eine Linie in halben Zellen ab: `f(Zelle, Länge in Zellen)`.
    pub fn line(&self, pts: &[Xy], mut f: impl FnMut(usize, f32)) {
        for s in pts.windows(2) {
            let (dx, dy) = (s[1].0 - s[0].0, s[1].1 - s[0].1);
            let len = dx.hypot(dy);
            let n = (len * 2.0).ceil().max(1.0);
            for i in 0..n as usize {
                let t = (i as f32 + 0.5) / n;
                if let Some(c) = self.index(s[0].0 + dx * t, s[0].1 + dy * t) {
                    f(c, len / n);
                }
            }
        }
    }

    /// Meer aus Küstenlinien (Wasser liegt in OSM rechts der Linie). Jede von der Küste umschlossene
    /// Fläche wird Meer oder Land, je nachdem, welche Seite sie häufiger berührt.
    pub fn sea(&self, coast: &[Vec<Xy>]) -> Vec<bool> {
        const NONE: u32 = u32::MAX;
        const WALL: u32 = u32::MAX - 1;
        let mut area = vec![NONE; self.w * self.h];
        // Auch die Nachbarzelle sperren, sonst schlüpft die Füllung an Ecken durch.
        for l in coast {
            let mut before = None;
            self.line(l, |c, _| {
                area[c] = WALL;
                if let Some(b) = before.replace(c) {
                    let (bx, cx) = (b % self.w, c % self.w);
                    if bx != cx && b / self.w != c / self.w {
                        area[b / self.w * self.w + cx] = WALL;
                    }
                }
            });
        }
        if coast.is_empty() {
            return vec![false; area.len()];
        }
        let mut votes: Vec<i32> = vec![];
        let mut stack = vec![];
        for s in 0..area.len() {
            if area[s] != NONE {
                continue;
            }
            let id = votes.len() as u32;
            votes.push(0);
            area[s] = id;
            stack.push(s);
            while let Some(c) = stack.pop() {
                let x = c % self.w;
                let near = [(x > 0).then(|| c - 1), (x + 1 < self.w).then_some(c + 1), c.checked_sub(self.w), (c + self.w < area.len()).then_some(c + self.w)];
                for n in near.into_iter().flatten() {
                    if area[n] == NONE {
                        area[n] = id;
                        stack.push(n);
                    }
                }
            }
        }
        for l in coast {
            for s in l.windows(2) {
                let (dx, dy) = (s[1].0 - s[0].0, s[1].1 - s[0].1);
                let len = dx.hypot(dy).max(1e-6);
                for i in 0..(len / 2.0).ceil() as usize {
                    let t = (i as f32 + 0.5) / (len / 2.0).ceil();
                    let (x, y) = (s[0].0 + dx * t, s[0].1 + dy * t);
                    let off = (dy / len * 2.0, -dx / len * 2.0);
                    for (sign, side) in [(1, 1.0), (-1, -1.0)] {
                        if let Some(c) = self.index(x + off.0 * side, y + off.1 * side)
                            && area[c] < WALL
                        {
                            votes[area[c] as usize] += sign;
                        }
                    }
                }
            }
        }
        area.iter().map(|&a| a < WALL && votes[a as usize] > 0).collect()
    }

    /// Bilinear zwischen den Zellmitten.
    pub fn sample(&self, v: &[f32], x: f32, y: f32) -> f32 {
        let x = (x - 0.5).clamp(0.0, self.w as f32 - 1.001);
        let y = (y - 0.5).clamp(0.0, self.h as f32 - 1.001);
        let (i, fx, fy) = (y as usize * self.w + x as usize, x.fract(), y.fract());
        (v[i] * (1.0 - fx) + v[i + 1] * fx) * (1.0 - fy) + (v[i + self.w] * (1.0 - fx) + v[i + self.w + 1] * fx) * fy
    }

    /// Tastet alle GeoTIFFs eines Ordners ab; Zellen ohne Kachel bleiben 0. `smooth` = bilinear.
    pub fn load(&self, dir: &Path, smooth: bool) -> Result<Vec<f32>, Box<dyn Error>> {
        let mut out = vec![0.0; self.w * self.h];
        let mut files: Vec<_> = std::fs::read_dir(dir)?.map(|e| e.map(|e| e.path())).collect::<Result<_, _>>()?;
        files.retain(|p| p.extension().is_some_and(|e| e == "tif"));
        files.sort();
        for p in files {
            self.load_one(&p, smooth, &mut out).map_err(|e| format!("{}: {e}", p.display()))?;
        }
        Ok(out)
    }

    fn load_one(&self, path: &Path, smooth: bool, out: &mut [f32]) -> Result<(), Box<dyn Error>> {
        let mut file = File::open(path)?;
        let mut d = Decoder::new(BufReader::new(File::open(path)?))?.with_limits(Limits::unlimited());
        let (tw, th) = d.dimensions()?;
        let scale = d.get_tag_f64_vec(Tag::ModelPixelScaleTag)?;
        let tie = d.get_tag_f64_vec(Tag::ModelTiepointTag)?;
        let palette = d.get_tag_u32(Tag::PhotometricInterpretation)? == 3;
        // Pixelgröße über 0,5 kann nur Meter sein (Web-Mercator), sonst Grad.
        let mercator = scale[0] > 0.5;
        let r = 6_378_137.0;
        let px = |lon: f64| ((if mercator { lon.to_radians() * r } else { lon }) - tie[3]) / scale[0];
        let py = |lat: f64| (tie[4] - if mercator { (lat.to_radians() / 2.0 + std::f64::consts::FRAC_PI_4).tan().ln() * r } else { lat }) / scale[1];
        let xs: Vec<f64> = (0..self.w).map(|x| px(self.latlon(x as f64 + 0.5, 0.0).1)).collect();
        let ys: Vec<f64> = (0..self.h).map(|y| py(self.latlon(0.0, y as f64 + 0.5).0)).collect();
        let clip = |v: f64, n: u32| v.clamp(0.0, n as f64) as usize;
        let (x0, x1) = (clip(xs[0] - 1.0, tw), clip(xs[self.w - 1] + 2.0, tw));
        let (y0, y1) = (clip(ys[self.h - 1] - 1.0, th), clip(ys[0] + 2.0, th));
        if x0 >= x1 || y0 >= y1 {
            return Ok(());
        }
        let (cw, ch) = d.chunk_dimensions();
        let (cw, ch) = (cw as usize, ch as usize);
        let across = (tw as usize).div_ceil(cw);
        let mut win = vec![0f32; (x1 - x0) * (y1 - y0)];
        for cy in y0 / ch..=(y1 - 1) / ch {
            for cx in x0 / cw..=(x1 - 1) / cw {
                let i = (cy * across + cx) as u32;
                // `tiff` lehnt Farbpaletten (WorldCover) ab, obwohl die Klassennummern reichen.
                let (row, data) = if palette {
                    let mut raw = vec![0; d.get_tag_u64_vec(Tag::TileByteCounts)?[i as usize] as usize];
                    file.seek(SeekFrom::Start(d.get_tag_u64_vec(Tag::TileOffsets)?[i as usize]))?;
                    file.read_exact(&mut raw)?;
                    let mut v = Vec::with_capacity(cw * ch);
                    flate2::read::ZlibDecoder::new(&raw[..]).read_to_end(&mut v)?;
                    (cw, DecodingResult::U8(v))
                } else {
                    (d.chunk_data_dimensions(i).0 as usize, d.read_chunk(i)?)
                };
                let mut put = |get: &dyn Fn(usize) -> f32, len: usize| {
                    for k in 0..len {
                        let (x, y) = (cx * cw + k % row, cy * ch + k / row);
                        if (x0..x1).contains(&x) && (y0..y1).contains(&y) {
                            win[(y - y0) * (x1 - x0) + x - x0] = get(k);
                        }
                    }
                };
                match &data {
                    DecodingResult::U8(v) => put(&|k| v[k] as f32, v.len()),
                    DecodingResult::F32(v) => put(&|k| v[k], v.len()),
                    _ => return Err("unerwarteter Pixeltyp".into()),
                }
            }
        }
        let ww = x1 - x0;
        out.par_chunks_mut(self.w).zip(&ys).for_each(|(row, &y)| {
            if y < 0.0 || y >= th as f64 {
                return;
            }
            for (o, &x) in row.iter_mut().zip(&xs) {
                if x < 0.0 || x >= tw as f64 {
                    continue;
                }
                if !smooth {
                    *o = win[(y as usize - y0) * ww + x as usize - x0];
                    continue;
                }
                let u = (x - 0.5 - x0 as f64).clamp(0.0, (ww - 1) as f64);
                let v = (y - 0.5 - y0 as f64).clamp(0.0, (y1 - y0 - 1) as f64);
                let (i, j) = (u as usize, v as usize);
                let (i2, j2) = ((i + 1).min(ww - 1), (j + 1).min(y1 - y0 - 1));
                let (fu, fv) = (u.fract() as f32, v.fract() as f32);
                let at = |i: usize, j: usize| win[j * ww + i];
                *o = (at(i, j) * (1.0 - fu) + at(i2, j) * fu) * (1.0 - fv) + (at(i, j2) * (1.0 - fu) + at(i2, j2) * fu) * fv;
            }
        });
        Ok(())
    }
}

/// Integralbild. Rechnet modulo 2³²; das Ergebnis stimmt, solange eine Einzelsumme hineinpasst.
pub struct Sums {
    w: usize,
    h: usize,
    s: Vec<u32>,
}

impl Sums {
    pub fn new(g: &Grid, v: &[u16]) -> Sums {
        let w = g.w + 1;
        let mut s = vec![0u32; w * (g.h + 1)];
        s[w..].par_chunks_mut(w).zip(v.par_chunks(g.w)).for_each(|(out, row)| {
            let mut sum = 0u32;
            for (o, &v) in out[1..].iter_mut().zip(row) {
                sum = sum.wrapping_add(v as u32);
                *o = sum;
            }
        });
        for y in 1..=g.h {
            let (a, b) = s.split_at_mut(y * w);
            for (o, &p) in b[..w].iter_mut().zip(&a[(y - 1) * w..]) {
                *o = o.wrapping_add(p);
            }
        }
        Sums { w: g.w, h: g.h, s }
    }
    /// Summe über das Quadrat mit `r` Zellen Rand um die Zelle (x, y).
    pub fn sum(&self, x: usize, y: usize, r: usize) -> u32 {
        let (x0, y0) = (x.saturating_sub(r).min(self.w), y.saturating_sub(r).min(self.h));
        let (x1, y1) = ((x + r + 1).min(self.w), (y + r + 1).min(self.h));
        let at = |x: usize, y: usize| self.s[y * (self.w + 1) + x];
        at(x1, y1).wrapping_sub(at(x0, y1)).wrapping_sub(at(x1, y0)).wrapping_add(at(x0, y0))
    }
    /// Mittel über dasselbe Quadrat.
    pub fn mean(&self, x: usize, y: usize, r: usize) -> f32 {
        self.sum(x, y, r) as f32 / ((2 * r + 1) * (2 * r + 1)) as f32
    }
    /// Kleinster Rand bis `max`, in dem etwas liegt, sonst `max`.
    pub fn nearest(&self, x: usize, y: usize, max: usize) -> usize {
        let (mut lo, mut hi) = (0, max);
        while lo < hi {
            let mid = (lo + hi) / 2;
            if self.sum(x, y, mid) > 0 { hi = mid } else { lo = mid + 1 }
        }
        lo
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn grid(n: usize) -> Grid {
        Grid { w: n, h: n, south: 0.0, west: 0.0, kx: 1.0, ky: 1.0 }
    }

    #[test]
    fn fill_respects_holes_and_borders() {
        let g = grid(10);
        let sq = |a: f32, b: f32| vec![(a, a), (b, a), (b, b), (a, b)];
        let mut n = 0;
        g.fill(&[sq(1.0, 9.0), sq(3.0, 5.0)], |a, b| n += b - a);
        assert_eq!(n, 64 - 4);
        n = 0;
        g.fill(&[sq(-5.0, 20.0)], |a, b| n += b - a);
        assert_eq!(n, 100);
    }

    #[test]
    fn sums_match_brute_force() {
        let g = grid(17);
        let v: Vec<u16> = (0..17 * 17).map(|i| (i * 7919 % 1000) as u16).collect();
        let s = Sums::new(&g, &v);
        for (x, y, r) in [(0, 0, 0), (3, 4, 2), (16, 16, 5), (8, 8, 30)] {
            let want: u32 = (0..17 * 17).filter(|i| (i % 17usize).abs_diff(x) <= r && (i / 17usize).abs_diff(y) <= r).map(|i| v[i] as u32).sum();
            assert_eq!(s.sum(x, y, r), want);
        }
        let mut one = vec![0; 17 * 17];
        one[5 * 17 + 9] = 1;
        assert_eq!(Sums::new(&g, &one).nearest(4, 5, 12), 5);
        assert_eq!(Sums::new(&g, &one).nearest(4, 5, 3), 3);
    }

    #[test]
    fn sea_is_right_of_coast() {
        let g = grid(20);
        // Küste läuft nach Norden: Land links (West), Meer rechts; davor eine Insel gegen den Uhrzeigersinn.
        let sea = g.sea(&[vec![(8.0, -1.0), (8.3, 21.0)], vec![(12.0, 8.0), (17.0, 8.0), (17.0, 13.0), (12.0, 13.0), (12.0, 8.0)]]);
        assert!(!sea[10 * 20 + 3] && sea[3 * 20 + 14] && sea[10 * 20 + 10] && !sea[10 * 20 + 14]);
        assert!(g.sea(&[]).iter().all(|s| !s));
    }
}
