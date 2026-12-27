//! Shared road graph loader for the browser and iPhone.
mod cells;
mod rd5;

// Share the packer's access and speed rules without its native PBF/raster dependencies.
mod osm {
    pub type Tags = Vec<(Box<str>, Box<str>)>;
    pub fn tag<'a>(tags: &'a Tags, key: &str) -> Option<&'a str> {
        tags.iter().find(|t| &*t.0 == key).map(|t| &*t.1)
    }
}
#[allow(dead_code)]
#[path = "../../packer/src/access.rs"]
mod access;

pub use cells::build;
