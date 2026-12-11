import XCTest
@testable import MeadowEngine

/// Guards a bug fix: the kid book lived in UserDefaults, which puts a write on disk only later, so an app reinstalled a
/// moment after a kid was removed opened with that kid back. The book must be in its file when `save` returns, and a
/// book saved by an earlier build must move to the file without losing a kid.
final class ProfileStoreTests: XCTestCase {
    var folder: URL!
    var defaults: UserDefaults!
    let suite = "meadow-profile-store-tests"
    var store: ProfileStore { ProfileStore(file: folder.appending(path: "Application Support/profiles.json"), defaults: defaults) }

    /// The three kids the UI tests use, Maya with a placement, the way the Family tab holds them.
    var book = ProfileBook()

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: "ProfileStoreTests-\(UUID().uuidString)")
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
        _ = try book.add(nickname: "Maya", ageGuess: 7, records: PlacementStub.synthetic().records)
        _ = try book.add(nickname: "Leo", ageGuess: 6)
        _ = try book.add(nickname: "Aaliyah-Rose", ageGuess: 8)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    /// What is on disk, read the way a fresh launch would, with nothing kept in memory.
    func bookOnDisk() throws -> ProfileBook {
        try JSONDecoder().decode(ProfileBook.self, from: Data(contentsOf: store.file))
    }

    func testARemovalIsOnDiskWhenSaveReturns() throws {
        XCTAssertTrue(store.save(book))
        let leo = try XCTUnwrap(book.profiles.first { $0.nickname == "Leo" })
        try book.remove(id: leo.id)
        XCTAssertTrue(store.save(book))
        XCTAssertEqual(try bookOnDisk().profiles.map(\.nickname), ["Maya", "Aaliyah-Rose"])
    }

    func testABookAnEarlierBuildSavedMovesToTheFileWithEveryKid() throws {
        defaults.set(try JSONEncoder().encode(book), forKey: "meadow.profiles.v1")
        XCTAssertEqual(store.load(), book)
        XCTAssertEqual(try bookOnDisk(), book)
        XCTAssertNil(defaults.object(forKey: "meadow.profiles.v1"), "no second copy is left behind")
    }

    func testTheSingleV0ProfileMovesToTheFile() throws {
        let maya = book.profiles[0]
        defaults.set(try JSONEncoder().encode(maya), forKey: "meadow.profile.v0")
        XCTAssertEqual(store.load().profiles, [maya])
        XCTAssertEqual(try bookOnDisk().profiles, [maya])
        XCTAssertNil(defaults.object(forKey: "meadow.profile.v0"))
    }
}
