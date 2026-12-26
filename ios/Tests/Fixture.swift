import XCTest

private final class Here {}

/// A file of the test bundle.
func resource(_ name: String) throws -> Data {
    let url = URL(filePath: name)
    return try Data(contentsOf: XCTUnwrap(Bundle(for: Here.self).url(forResource: url.deletingPathExtension().lastPathComponent, withExtension: url.pathExtension)))
}
