use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::{env, error::Error, fs, path::Path};

#[derive(Deserialize)] struct RegionDef { name: std::collections::BTreeMap<String,String>, country: String, bbox: [f64;4] }
#[derive(Serialize, Deserialize, Clone, PartialEq, Eq)] struct FileInfo { name:String, size:u64, sha256:String }
#[derive(Serialize, Deserialize, Clone)] struct Region { id:String, name:std::collections::BTreeMap<String,String>, country:String, bbox:[f64;4], osm_date:String, format:u32, files:Vec<FileInfo> }
#[derive(Serialize, Deserialize)] struct CatalogEntry { id:String, name:std::collections::BTreeMap<String,String>, country:String, size:u64, url:String, files:Vec<FileInfo> }
#[derive(Serialize, Deserialize)] struct Catalog { format:u32, regions:Vec<CatalogEntry> }
fn hash(p:&Path)->Result<FileInfo,Box<dyn Error>> { let b=fs::read(p)?; let name=p.file_name().unwrap().to_string_lossy().into_owned(); Ok(FileInfo{name,size:b.len() as u64,sha256:format!("{:x}",Sha256::digest(&b))}) }
fn json<T:Serialize>(p:&Path,v:&T)->Result<(),Box<dyn Error>> { let mut b=serde_json::to_vec_pretty(v)?; b.push(b'\n'); fs::write(p,b)?; Ok(()) }
fn region(id:&str,dir:&Path)->Result<(),Box<dyn Error>> {
 let defs:std::collections::BTreeMap<String,RegionDef>=serde_json::from_slice(&fs::read("packer/regions.json")?)?;
 let d=defs.get(id).ok_or("unknown region id")?;
 let mut files=vec![hash(&dir.join("graph.bin"))?,hash(&dir.join("search.bin"))?];
 for prefix in ["map-","relief-"] { let mut found=Vec::new(); for e in fs::read_dir(dir)? { let p=e?.path(); let n=p.file_name().unwrap().to_string_lossy(); if n.starts_with(prefix)&&n.ends_with(".pmtiles")&&p.is_file(){found.push(hash(&p)?);} } if found.len()!=1{return Err(format!("expected exactly one {prefix}*.pmtiles").into())} files.extend(found); }
 files.sort_by(|a,b|a.name.cmp(&b.name));
 let osm_date=env::var("OSM_DATE").map_err(|_|"OSM_DATE must be set (YYYY-MM-DD)")?;
 let r=Region{id:id.into(),name:d.name.clone(),country:d.country.clone(),bbox:d.bbox,osm_date,format:1,files};
 json(&dir.join("region.json"),&r)?;
 fs::write(dir.join("NOTICE"),NOTICE)?; Ok(())
}
const NOTICE:&str="OpenStreetMap data is available under the Open Database License (ODbL) 1.0.\n© OpenStreetMap contributors. https://www.openstreetmap.org/copyright\nhttps://opendatacommons.org/licenses/odbl/1-0/\n\nContains information from ScenicOrNot, made available under the Open Database License (ODbL).\nhttps://scenic-or-not.co.uk/\nhttps://opendatacommons.org/licenses/odbl/1-0/\n\nCopernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved.\n\nThe organisations in charge of the Copernicus programme by law or by delegation do not accept any liability for any use of this product.\n\nESA WorldCover 2021 © ESA WorldCover consortium. https://doi.org/10.5281/zenodo.7254221\n";
fn catalog(out:&Path,base:&str,dirs:&[String])->Result<(),Box<dyn Error>> { let mut regions=Vec::new(); for dir in dirs { let d=Path::new(dir); let r:Region=serde_json::from_slice(&fs::read(d.join("region.json"))?)?; let mut files=Vec::new(); for f in r.files { let mut x=hash(&d.join(&f.name))?; if x.size>=2_000_000_000{return Err(format!("{} exceeds 2 GB",f.name).into())} x.name=format!("{}-{}",r.id,x.name); files.push(x); } let size=files.iter().map(|f|f.size).sum(); let url=format!("{}/{}",base.trim_end_matches('/'),r.id); regions.push(CatalogEntry{id:r.id,name:r.name,country:r.country,size,url,files}); } regions.sort_by(|a,b|a.id.cmp(&b.id)); json(out,&Catalog{format:1,regions}) }
fn check(cat:&Path,root:&Path)->Result<(),Box<dyn Error>> { let c:Catalog=serde_json::from_slice(&fs::read(cat)?)?; for r in c.regions { let d=root.join(&r.id); let info:Region=serde_json::from_slice(&fs::read(d.join("region.json"))?)?; for f in info.files { let got=hash(&d.join(&f.name))?; if got!=f{return Err(format!("damaged or swapped file in {}",r.id).into())} } } Ok(()) }
fn run()->Result<(),Box<dyn Error>> { let a:Vec<String>=env::args().skip(1).collect(); match a.first().map(String::as_str) {Some("region") if a.len()==3=>region(&a[1],Path::new(&a[2])),Some("catalog") if a.len()>=4=>catalog(Path::new(&a[1]),&a[2],&a[3..]),Some("check") if a.len()==3=>check(Path::new(&a[1]),Path::new(&a[2])),_=>Err("usage: release region <id> <dir> | catalog <output.json> <base-url> <dir>… | check <catalog.json> <dir>".into())} }
fn main(){if let Err(e)=run(){eprintln!("release: {e}");std::process::exit(1)}}
#[cfg(test)] mod tests {
 use super::*;
 #[test] fn missing_damaged_and_swapped_files_fail_validation() {
  let t=std::env::temp_dir().join(format!("release-test-{}",std::process::id())); let _=fs::remove_dir_all(&t); fs::create_dir_all(&t).unwrap();
  fs::write(t.join("a"),b"one").unwrap(); fs::write(t.join("b"),b"two").unwrap(); let a=hash(&t.join("a")).unwrap(); let b=hash(&t.join("b")).unwrap();
  let validate=|f:&FileInfo| hash(&t.join(&f.name)).is_ok_and(|got|got==*f);
  assert!(validate(&a)); fs::remove_file(t.join("a")).unwrap(); assert!(!validate(&a));
  fs::write(t.join("a"),b"bad").unwrap(); assert!(!validate(&a)); fs::write(t.join("a"),b"one").unwrap();
  let swapped=FileInfo{name:"a".into(),size:b.size,sha256:b.sha256}; assert!(!validate(&swapped)); let _=fs::remove_dir_all(t);
 }
}
