pub mod access;
pub mod beaches;
pub mod features;
pub mod graph;
pub mod osm;
pub mod pois;
pub mod raster;
pub mod search;

/// packer/regions.json, or the file in `LONGCUT_REGIONS` (same format): regions somebody asked for are not in it.
pub fn regions() -> std::io::Result<String> {
    match std::env::var_os("LONGCUT_REGIONS") {
        Some(file) => std::fs::read_to_string(file),
        None => Ok(include_str!("../regions.json").into()),
    }
}
