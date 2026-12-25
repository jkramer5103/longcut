use longcut_core::{
    engine::Engine,
    format::{Edge, Meta, Node, Raw as GraphRaw, access},
    search::{Entry, NONE, Raw as SearchRaw, index_words, kind},
};

fn main() {
    let mut graph = GraphRaw {
        meta: Meta {
            id: "test".into(),
            name: "Testregion".into(),
            bbox: [53.5, 9.9, 53.7, 10.1],
            ..Meta::default()
        },
        nodes: vec![
            Node {
                lat: 535_500_000,
                lon: 99_900_000,
            },
            Node {
                lat: 535_600_000,
                lon: 100_000_000,
            },
        ],
        ..GraphRaw::default()
    };
    let road = graph.add_string("Hauptstraße");
    graph.edges.push(Edge {
        a: 0,
        b: 1,
        len_dm: 13_000,
        name: road,
        class: 8,
        access: access::FOOT
            | access::BIKE
            | access::SCOOTER
            | ((access::FOOT | access::BIKE | access::SCOOTER) << 4),
        ..Edge::default()
    });
    graph.link();

    let mut search = SearchRaw::default();
    let mut strings = GraphRaw::default();
    let place = strings.add_string("Hamburg");
    search.strings = strings.strings;
    search.entries.push(Entry {
        lat: 535_500_000,
        lon: 99_900_000,
        name: place,
        place: NONE,
        kind: kind("place"),
        words: 1,
        ..Entry::default()
    });
    for word in index_words("Hamburg") {
        search.words.entry(word).or_default().push(0);
    }

    let graph_bytes = graph.to_bytes();
    let search_bytes = search.to_bytes();
    let native = Engine::new(1_500_000);
    native
        .add_region("test", &graph_bytes, &search_bytes)
        .unwrap();
    let requests = [
        br#"{"m":"regions","p":{}}"#.as_slice(),
        br#"{"m":"route","p":{"from":[53.55002,9.99002],"to":[53.55998,10.00000],"profile":"foot","time":1782040000,"only":"direct"}}"#.as_slice(),
        br#"{"m":"search","p":{"q":"Hamburg","limit":5}}"#.as_slice(),
    ];
    let expected: Vec<_> = requests.iter().map(|req| native.call(req)).collect();
    println!(
        "{}",
        serde_json::json!({
            "graph": base64(&graph_bytes),
            "search": base64(&search_bytes),
            "expected": expected.iter().map(|v| String::from_utf8_lossy(v).to_string()).collect::<Vec<_>>(),
            "requests": requests.iter().map(|v| String::from_utf8_lossy(v).to_string()).collect::<Vec<_>>(),
        })
    );
}

fn base64(bytes: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(bytes.len().div_ceil(3) * 4);
    for chunk in bytes.chunks(3) {
        let n = (u32::from(chunk[0]) << 16)
            | (u32::from(*chunk.get(1).unwrap_or(&0)) << 8)
            | u32::from(*chunk.get(2).unwrap_or(&0));
        for i in [18, 12, 6, 0] {
            out.push(TABLE[((n >> i) & 63) as usize] as char);
        }
        if chunk.len() < 3 {
            out.truncate(out.len() - (3 - chunk.len()));
            out.push_str(&"=".repeat(3 - chunk.len()));
        }
    }
    out
}
