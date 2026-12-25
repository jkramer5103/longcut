//! Liest OSM-Auszüge auf einen Ausschnitt begrenzt. Mehrere Dateien dürfen sich überlappen.

use osmpbf::{BlobDecode, BlobReader, Element, RelMemberType};
use rayon::prelude::*;
use std::collections::HashSet;
use std::path::PathBuf;
use longcut_core::format::Node;

pub type Tags = Vec<(Box<str>, Box<str>)>;

pub fn tag<'a>(tags: &'a Tags, key: &str) -> Option<&'a str> {
    tags.iter().find(|t| &*t.0 == key).map(|t| &*t.1)
}

/// Süd, West, Nord, Ost in Grad.
pub type Bbox = [f64; 4];

pub struct Way {
    pub id: i64,
    pub tags: Tags,
    /// Knoten-IDs; Knoten außerhalb des Ausschnitts fehlen in `Osm::coord`.
    pub refs: Vec<i64>,
}

pub struct Rel {
    pub id: i64,
    pub tags: Tags,
    /// Weg-ID und Rolle.
    pub ways: Vec<(i64, Box<str>)>,
    /// Knoten-ID und Rolle.
    pub nodes: Vec<(i64, Box<str>)>,
}

#[derive(Default)]
pub struct Osm {
    /// Nach ID sortiert.
    ids: Vec<i64>,
    pos: Vec<Node>,
    pub nodes: Vec<(i64, Node, Tags)>,
    /// Nach ID sortiert, ohne Doppelte.
    pub ways: Vec<Way>,
    pub rels: Vec<Rel>,
}

impl Osm {
    /// Fügt einen Knoten an; IDs müssen aufsteigend kommen.
    #[cfg(test)]
    pub(crate) fn push_node(&mut self, id: i64, at: Node, tags: &[(&str, &str)]) {
        self.ids.push(id);
        self.pos.push(at);
        if !tags.is_empty() {
            self.nodes.push((id, at, tags.iter().map(|t| (t.0.into(), t.1.into())).collect()));
        }
    }
    pub fn coord(&self, id: i64) -> Option<Node> {
        self.ids.binary_search(&id).ok().map(|i| self.pos[i])
    }
    pub fn way(&self, id: i64) -> Option<&Way> {
        self.ways.binary_search_by_key(&id, |w| w.id).ok().map(|i| &self.ways[i])
    }

    /// `node`/`way`/`rel` entscheiden anhand der Tags, was gebraucht wird. Wege, die Teil einer
    /// gewünschten Relation sind, bleiben auch ohne passende Tags erhalten.
    pub fn read(
        files: &[PathBuf],
        bbox: Bbox,
        node: impl Fn(&Tags) -> bool + Sync,
        way: impl Fn(&Tags) -> bool + Sync,
        rel: impl Fn(&Tags) -> bool + Sync,
    ) -> Result<Osm, Box<dyn std::error::Error>> {
        let mut o = Osm::default();
        o.rels = each(files, |e, out: &mut Vec<Rel>| {
            if let Element::Relation(r) = e {
                let tags = own(r.tags());
                if rel(&tags) {
                    let of = |kind| r.members().filter(|m| m.member_type == kind).map(|m| (m.member_id, m.role().unwrap_or("").into())).collect();
                    out.push(Rel { id: r.id(), tags, ways: of(RelMemberType::Way), nodes: of(RelMemberType::Node) });
                }
            }
        })?;
        o.rels.par_sort_unstable_by_key(|r| r.id);
        o.rels.dedup_by_key(|r| r.id);
        let parts: HashSet<i64> = o.rels.iter().flat_map(|r| r.ways.iter().map(|w| w.0)).collect();

        let [s, w, n, e] = bbox.map(|v| (v * 1e7) as i32);
        let inside = |p: Node| p.lat >= s && p.lat <= n && p.lon >= w && p.lon <= e;
        type Found = (i64, Node, Option<Tags>);
        let push = |out: &mut Vec<Found>, id, p: Node, tags: &dyn Fn() -> Tags| {
            if inside(p) {
                let t = tags();
                out.push((id, p, (!t.is_empty() && node(&t)).then_some(t)));
            }
        };
        let mut all = each(files, |e, out: &mut Vec<Found>| match e {
            Element::DenseNode(d) => push(out, d.id(), Node { lat: d.decimicro_lat(), lon: d.decimicro_lon() }, &|| own(d.tags())),
            Element::Node(d) => push(out, d.id(), Node { lat: d.decimicro_lat(), lon: d.decimicro_lon() }, &|| own(d.tags())),
            _ => {}
        })?;
        all.par_sort_unstable_by_key(|n| n.0);
        all.dedup_by_key(|n| n.0);
        for (id, p, tags) in all {
            o.ids.push(id);
            o.pos.push(p);
            if let Some(t) = tags {
                o.nodes.push((id, p, t));
            }
        }

        o.ways = each(files, |e, out: &mut Vec<Way>| {
            if let Element::Way(w) = e {
                let tags = own(w.tags());
                if (way(&tags) || parts.contains(&w.id())) && w.refs().any(|r| o.ids.binary_search(&r).is_ok()) {
                    out.push(Way { id: w.id(), tags, refs: w.refs().collect() });
                }
            }
        })?;
        o.ways.par_sort_unstable_by_key(|w| w.id);
        o.ways.dedup_by_key(|w| w.id);
        Ok(o)
    }
}

fn own<'a>(tags: impl Iterator<Item = (&'a str, &'a str)>) -> Tags {
    tags.map(|(k, v)| (k.into(), v.into())).collect()
}

/// Wendet `f` parallel auf alle Elemente aller Dateien an.
fn each<T: Send>(
    files: &[PathBuf],
    f: impl Fn(Element, &mut Vec<T>) + Sync,
) -> Result<Vec<T>, Box<dyn std::error::Error>> {
    let mut all = vec![];
    for path in files {
        let parts: Vec<Result<Vec<T>, osmpbf::Error>> = BlobReader::from_path(path)?
            .par_bridge()
            .map(|blob| {
                let mut out = vec![];
                if let BlobDecode::OsmData(block) = blob?.decode()? {
                    block.for_each_element(|e| f(e, &mut out));
                }
                Ok(out)
            })
            .collect();
        for p in parts {
            all.extend(p?);
        }
    }
    Ok(all)
}
