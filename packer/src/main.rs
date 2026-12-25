mod osm;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    // Probe: Lesezeit und Mengen.
    let a: Vec<String> = std::env::args().skip(1).collect();
    let bbox: Vec<f64> = a[0].split(',').map(|v| v.parse()).collect::<Result<_, _>>()?;
    let files: Vec<_> = a[1..].iter().map(Into::into).collect();
    let t = std::time::Instant::now();
    let o = osm::Osm::read(&files, bbox.try_into().unwrap(), |_| true, |t| osm::tag(t, "highway").is_some(), |_| false)?;
    println!("{} Knoten mit Tags, {} Wege, {:?}", o.nodes.len(), o.ways.len(), t.elapsed());
    Ok(())
}
