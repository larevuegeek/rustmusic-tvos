import Foundation
import Testing
@testable import RustMusic

/// Logique des pages de détail : clés de listes, disques et sortie d'un album, genres d'un
/// artiste. (Les paroles et la minuterie reviennent avec le lecteur, étape 4 du portage.)
struct DetailScreensTests {
    private func track(_ id: String, disc: Int = 1, genre: String? = nil, tags: String? = nil) -> Track {
        Track(id: id, path: "/music/\(id).flac", title: id, genre: genre, discNumber: disc, tags: tags)
    }

    // MARK: Clés de listes

    @Test func occurrenceKeysAreUniqueAndSurviveRemovals() {
        #expect(occurrenceKeys(["a", "b", "a", "c", "a"]) == ["a#1", "b#1", "a#2", "c#1", "a#3"])
        // Retirer un titre ne change pas la clé des suivants (contrairement à leur position)
        #expect(occurrenceKeys(["a", "a", "c", "a"]) == ["a#1", "a#2", "c#1", "a#3"])
        #expect(occurrenceKeys(["b", "c"]) == ["b#1", "c#1"])
        #expect(occurrenceKeys([]).isEmpty)
    }

    // MARK: Album

    @Test func albumDiscsKeepFirstAppearanceOrder() {
        let tracks = [track("a", disc: 2), track("b", disc: 1), track("c", disc: 2), track("d", disc: 1), track("e", disc: 3)]
        #expect(albumDiscs(tracks) == [
            AlbumDisc(id: 2, indices: [0, 2]), AlbumDisc(id: 1, indices: [1, 3]), AlbumDisc(id: 3, indices: [4]),
        ])
        #expect(albumDiscs([]).isEmpty)
    }

    /// La date de sortie est un jour du calendrier : lue et écrite en UTC, elle ne recule pas
    /// d'un jour dans les fuseaux à l'ouest de Greenwich.
    @Test func albumReleaseReadsTagsAndKeepsTheDay() throws {
        let tags = #"{"custom_tags": {"releasedate": "2001-05-14T00:00:00", "Label": " Virgin "}, "copyright": "2001 EMI"}"#
        let release = AlbumRelease(tracks: [track("a"), track("b", tags: "pas du JSON"), track("c", tags: tags)])
        #expect(release.label == "Virgin")
        #expect(release.copyright == "© 2001 EMI")
        #expect(release.lines(year: 1999, locale: Locale(identifier: "fr_FR")) == ["Sorti le 14 mai 2001", "Label : Virgin", "© 2001 EMI"])
        // Le jour suit la langue de l'appareil, toujours en UTC
        let released = try #require(release.date)
        #expect(released.formatted(AlbumRelease.dayStyle(Locale(identifier: "fr_FR"))) == "14 mai 2001")
        #expect(released.formatted(AlbumRelease.dayStyle(Locale(identifier: "en_US"))) == "May 14, 2001")

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        let day = AlbumRelease.releaseDay("1997-12-31").map { utc.dateComponents([.year, .month, .day, .hour], from: $0) }
        #expect(day == DateComponents(year: 1997, month: 12, day: 31, hour: 0))
        #expect(AlbumRelease.releaseDay("1997") == nil)
        #expect(AlbumRelease.releaseDay("1997-02-30") == nil)
        // Sans jour complet : l'année de l'album
        #expect(AlbumRelease(tracks: [track("a", tags: #"{"date": "1997"}"#)]).lines(year: 1997) == ["Sorti en 1997"])
        #expect(AlbumRelease(tracks: []).lines(year: nil).isEmpty)
    }

    // MARK: Artiste

    @Test func topGenresByCountThenFirstAppearance() {
        let tracks = [
            track("1", genre: "Jazz"), track("2", genre: "Rock"), track("3", genre: "Rock"), track("4", genre: " "),
            track("5", genre: "Soul"), track("6", genre: "Funk"), track("7", genre: "Soul"), track("8"),
        ]
        #expect(topGenres(tracks) == ["Rock", "Soul", "Jazz"])
        #expect(topGenres([]).isEmpty)
    }
}
