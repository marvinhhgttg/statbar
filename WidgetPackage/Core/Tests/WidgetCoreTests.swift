import XCTest
@testable import StatBarWidgetCore

final class WidgetCoreTests: XCTestCase {
    private var now: Date { SBWMath.utc("2026-12-04T20:00:00Z")! }
    private func game(id: Int = 1, league: String = "bl1", season: Int = 2026,
                      finished: Bool = false, kickoff: String? = "2026-12-04T19:00:00Z",
                      results: [[String: Any]] = [], goals: [[String: Any]] = []) throws -> SBWGame {
        var object: [String: Any] = ["matchID": id, "leagueShortcut": league, "leagueSeason": season,
            "matchIsFinished": finished, "team1": ["teamId":1,"teamName":"Team 1"],
            "team2": ["teamId":2,"teamName":"Team 2"], "matchResults":results,"goals":goals]
        if let kickoff { object["matchDateTimeUTC"] = kickoff }
        return try JSONDecoder().decode(SBWGame.self, from: JSONSerialization.data(withJSONObject: object))
    }
    private func result(_ home: Int, _ away: Int, kind: String = "After90Minutes", type: Int = 2) -> [String: Any] {
        ["pointsTeam1":home,"pointsTeam2":away,"resultTypeKind":kind,"resultTypeID":type]
    }
    private func table() -> [SBWTableRow] {
        (1...18).map { SBWTableRow(teamInfoId:$0,teamName:"Team \($0)",matches:0,won:0,draw:0,lost:0,goalDiff:0,points:0,goals:0,opponentGoals:0) }
    }
    func testMissingResultIsNotZeroZero() throws { XCTAssertNil(try game().score(at:now)) }
    func testReportedZeroZeroIsPreserved() throws { XCTAssertEqual(try game(results:[result(0,0)]).score(at:now)?.text,"0:0") }
    func testFutureScoresAreHidden() throws { XCTAssertNil(try game(kickoff:"2026-12-05T19:00:00Z",results:[result(2,1)]).score(at:now)) }
    func testExplicitKindOverridesLegacyID() throws {
        let g = try game(finished:true,results:[result(1,0,kind:"HalfTime",type:2)])
        XCTAssertEqual(g.score(at:now)?.phase,0);XCTAssertFalse(g.confirmedFinal(at:now))
    }
    func testUnknownKindDoesNotFallBackToID() throws { XCTAssertNil(try game(results:[result(1,0,kind:"Unmapped")]).score(at:now)) }
    func testConflictingScoresAreNotPickedArbitrarily() throws { XCTAssertNil(try game(results:[result(1,0),result(2,0)]).score(at:now)) }
    func testNegativeScoreIsRejected() throws { XCTAssertNil(try game(results:[result(-1,0)]).score(at:now)) }
    func testHalfTimeDoesNotBecomeFinal() throws { XCTAssertFalse(try game(finished:true,results:[result(0,0,kind:"HalfTime",type:1)]).confirmedFinal(at:now)) }
    func testLeagueFinalZeroZeroIsFinal() throws { XCTAssertTrue(try game(finished:true,results:[result(0,0)]).confirmedFinal(at:now)) }
    func testCupDrawHasNoConfirmedDecision() throws { XCTAssertFalse(try game(league:"dfb",finished:true,results:[result(1,1)]).confirmedFinal(at:now)) }
    func testPenaltyValueIsNotAddedTo120MinuteScore() throws {
        let g=try game(league:"dfb",finished:true,results:[result(1,1),result(1,1,kind:"AfterExtraTime",type:4),result(4,3,kind:"AfterPenalties",type:5)])
        XCTAssertEqual(g.score(at:now)?.text,"4:3");XCTAssertTrue(g.confirmedFinal(at:now))
    }
    func testCupContradictionRemainsOpen() throws {
        let g=try game(league:"dfb",finished:true,results:[result(2,1),result(4,3,kind:"AfterPenalties",type:5)])
        XCTAssertFalse(g.confirmedFinal(at:now))
    }
    func testGoalAfterHalfTimeCanUpdateReportedScore() throws {
        let g=try game(results:[result(1,0,kind:"HalfTime",type:1)],goals:[["goalID":2,"scoreTeam1":2,"scoreTeam2":1]])
        XCTAssertEqual(g.score(at:now)?.text,"2:1");XCTAssertFalse(g.confirmedFinal(at:now))
    }
    func testCompositeKeysNeverCollideAcrossSeasonOrLeague() {
        XCTAssertNotEqual(SBWKey("bl1|2026|1"),SBWKey("bl2|2026|1"))
        XCTAssertNotEqual(SBWKey("bl1|2026|1"),SBWKey("bl1|2025|1"))
        XCTAssertNil(SBWKey("bl1|2026|-1"));XCTAssertNil(SBWKey("../|2026|1"))
    }
    func testWomenEndpointMatchesHost() { XCTAssertEqual(SBWLeague.women.rawValue,"ffb1") }
    func testSummerAndWinterDaysUseLocalCalendar() throws {
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(identifier:"Europe/Berlin")!
        XCTAssertEqual(calendar.dateInterval(of:.day,for:SBWMath.utc("2026-03-29T12:00:00Z")!)!.duration,23*3600)
        XCTAssertEqual(calendar.dateInterval(of:.day,for:SBWMath.utc("2026-10-25T12:00:00Z")!)!.duration,25*3600)
    }
    func testNextMidnightIsExcluded() throws {
        var calendar=Calendar(identifier:.gregorian);calendar.timeZone=TimeZone(identifier:"Europe/Berlin")!
        let before=try game(id:1,kickoff:"2026-12-04T22:59:59Z")
        let after=try game(id:2,kickoff:"2026-12-04T23:00:00Z")
        XCTAssertEqual(SBWMath.day([before,after],at:now,calendar:calendar).map(\.matchID),[1])
    }
    func testUndatedMatchesAreNotAssignedToToday() throws { XCTAssertTrue(SBWMath.day([try game(kickoff:nil)],at:now).isEmpty) }
    func testSeasonRollsAtBerlinJulyBoundary() {
        XCTAssertEqual(SBWMath.season(at:SBWMath.utc("2026-06-30T21:59:59Z")!),2025)
        XCTAssertEqual(SBWMath.season(at:SBWMath.utc("2026-06-30T22:00:00Z")!),2026)
    }
    func testProjectionAddsPointsOnceOnly() throws {
        let games=[try game(results:[result(2,1)])]
        let projected=SBWMath.project(table(),games:games,league:.bundesliga,at:now,fresh:true)
        XCTAssertTrue(projected.provisional);XCTAssertEqual(projected.rows.first?.points,3)
        let again=SBWMath.project(projected.rows,games:games,league:.bundesliga,at:now,fresh:true)
        XCTAssertFalse(again.provisional);XCTAssertEqual(again.rows.first?.points,3)
    }
    func testStaleDataNeverProjects() throws {
        XCTAssertFalse(SBWMath.project(table(),games:[try game(results:[result(2,1)])],league:.bundesliga,at:now,fresh:false).provisional)
    }
    func testIncompleteTableNeverProjects() throws {
        XCTAssertFalse(SBWMath.project(Array(table().prefix(17)),games:[try game(results:[result(2,1)])],league:.bundesliga,at:now,fresh:true).provisional)
    }
    func testCupNeverGetsLeaguePoints() throws {
        XCTAssertFalse(SBWMath.project(table(),games:[try game(league:"dfb",results:[result(2,1)])],league:.cup,at:now,fresh:true).provisional)
    }
    func testDuplicateActiveMatchIsRejected() throws {
        let g=try game(results:[result(2,1)])
        XCTAssertFalse(SBWMath.project(table(),games:[g,g],league:.bundesliga,at:now,fresh:true).provisional)
    }
    func testHalfTimeOnlyDoesNotProject() throws {
        XCTAssertFalse(SBWMath.project(table(),games:[try game(results:[result(1,0,kind:"HalfTime",type:1)])],league:.bundesliga,at:now,fresh:true).provisional)
    }
    func testRoutesRoundTripExactScope() {
        let key=SBWKey(league:.womenCup,season:2026,matchID:17)
        XCTAssertEqual(SBWRoute(SBWLinks.make("match",league:key.league,season:key.season,matchID:key.matchID)!),.match(key))
        XCTAssertEqual(SBWRoute(SBWLinks.make("today")!),.today(nil))
    }
    func testMaliciousAndAmbiguousRoutesAreRejected() {
        for text in ["https://evil.test/today","statbar-widget://today?league=bl1&league=bl2",
                     "statbar-widget://today?season=2026","statbar-widget://table?league=dfb&season=2026",
                     "statbar-widget://match?league=bl1&season=2026&match=-1","statbar-widget://user:pass@today"] {
            XCTAssertNil(SBWRoute(URL(string:text)!))
        }
    }
}


final class HSVPortraitWidgetTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func input(live: Bool = false, finished: Bool = false) -> SBWHSVInput {
        let names = (0..<18).map { $0 == 0 ? "Hamburger SV" : "Team \($0)" }
        let table = names.enumerated().map { SBWHSVTeam(name: $0.element,points: 30-$0.offset + ($0.offset == 0 && (live || finished) ? 3 : 0)) }
        let games = (0..<9).map { index in
            SBWHSVFixture(id: index+1,home: names[2*index],away: names[2*index+1],
                kickoff: now.addingTimeInterval(index == 0 && (live || finished) ? -1800 : 3600),finished: index == 0 && finished,
                homeScore: index == 0 && (live || finished) ? 1 : nil,awayScore: index == 0 && (live || finished) ? 0 : nil,
                included: index == 0 && (live || finished) ? 0 : nil)
        }
        return SBWHSVInput(season: 2026,round: 12,at: now,tableAt: now,gamesAt: now,table: table,games: games)
    }
    func testPortraitInputHasNineGamesAndAllTeams() throws { try SBWHSVMath.validate(input()); XCTAssertEqual(input().games.count,9) }
    func testFutureHsvWinAddsThreeExactlyOnce() throws {
        let value = input(); let result = try SBWHSVMath.evaluate(value,game: value.games[0],now: now)
        XCTAssertNil(result.selected); XCTAssertEqual(result.rows[0].points,33)
    }
    func testLiveWinIsNotCountedTwice() throws {
        let value = input(live: true); let result = try SBWHSVMath.evaluate(value,game: value.games[0],now: now)
        XCTAssertEqual(result.rows[0],try SBWHSVMath.summary(value)); XCTAssertEqual(result.rows[1].points,31)
    }
    func testFinishedWinIsReplacedNotAdded() throws {
        let value = input(finished: true); let result = try SBWHSVMath.evaluate(value,game: value.games[0],now: now)
        XCTAssertEqual(result.rows[0],try SBWHSVMath.summary(value)); XCTAssertEqual(result.rows[2].points,30)
    }
    func testStaleInputIsNotRated() {
        let value = input(); XCTAssertThrowsError(try SBWHSVMath.evaluate(value,game: value.games[0],now: now.addingTimeInterval(301)))
    }
    func testHsvRemainsFirst() { XCTAssertTrue(SBWHSVMath.ordered(input()).first!.hsv) }
    func testNoFabricatedFutureZeroZero() { XCTAssertNil(input().games[0].score) }
    func testIdentityNormalization() { XCTAssertTrue(SBWHSVMath.isHSV("Hamburger SV")); XCTAssertFalse(SBWHSVMath.isHSV("Hamburger SV II")) }
    func testHostAndWidgetPolicyBothFailClosed() {
        XCTAssertFalse(SBWHSVPolicy(enabled: true,spoiler: true).allowed)
        XCTAssertFalse(SBWHSVPolicy(enabled: false,spoiler: false).allowed)
        XCTAssertTrue(SBWHSVPolicy(enabled: true,spoiler: false).allowed)
    }
    func testProtectedStoreNeverReturnsSnapshotBeforeExplicitPolicy() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SBWHSVStore(directory: directory)
        XCTAssertNil(store.policy()); XCTAssertNil(store.input())
        XCTAssertThrowsError(try store.setInput(input()))
        _ = try store.setPolicy(SBWHSVPolicy(enabled: true,spoiler: false)); try store.setInput(input())
        XCTAssertNotNil(store.input())
        _ = try store.setPolicy(SBWHSVPolicy(enabled: true,spoiler: true)); XCTAssertNil(store.input())
    }
    func testNoPrivateContainerFallback() { XCTAssertNil(SBWHSVStore(directory: nil).policy()) }
    func testSnapshotSemanticIdentityIgnoresFetchTimesOnly() {
        let value = input(); var newer = value
        newer.at = now.addingTimeInterval(60); newer.tableAt = newer.at; newer.gamesAt = newer.at
        XCTAssertEqual(value.semanticData(),newer.semanticData())
    }
    func testOldWidgetRoutesRemainValidAndNewRouteIsStrict() {
        XCTAssertNotNil(SBWRoute(URL(string:"statbar-widget://table?league=bl1&season=2026")!))
        XCTAssertEqual(SBWRoute(URL(string:"statbar-widget://hsvcheck?league=bl1&season=2026&match=1")!),.hsvCheck(2026,1))
        XCTAssertNil(SBWRoute(URL(string:"statbar-widget://hsvcheck?league=bl2&season=2026")!))
        XCTAssertNil(SBWRoute(URL(string:"statbar-widget://hsvcheck?league=bl1&season=2026&match=-1")!))
    }
    private func rawGames(live: Bool) throws -> [SBWGame] {
        try (0..<9).map { index in
            let object: [String:Any] = ["matchID":index+1,"leagueSeason":2026,"leagueShortcut":"bl1",
                "matchDateTimeUTC":ISO8601DateFormatter().string(from: now.addingTimeInterval(index == 0 && live ? -1800 : 3600)),
                "matchIsFinished":false,"group":["groupOrderID":12,"groupName":"12. Spieltag"],
                "team1":["teamId":2*index+1,"teamName":index == 0 ? "Hamburger SV" : "Team \(2*index)"],
                "team2":["teamId":2*index+2,"teamName":"Team \(2*index+1)"],
                "matchResults":index == 0 && live ? [["pointsTeam1":1,"pointsTeam2":0,"resultTypeID":2,"resultTypeKind":"After90Minutes"]] : [],"goals":[]]
            return try JSONDecoder().decode(SBWGame.self,from: JSONSerialization.data(withJSONObject: object))
        }
    }
    private func rawTable(included: Bool) -> [SBWTableRow] {
        (0..<18).map { index in
            let affected = included && index < 2, win = affected && index == 0, loss = affected && index == 1
            return SBWTableRow(teamInfoId:index+1,teamName:index == 0 ? "Hamburger SV" : "Team \(index)",
                matches:affected ? 1 : 0,won:win ? 1 : 0,draw:0,lost:loss ? 1 : 0,
                goalDiff:win ? 1 : (loss ? -1 : 0),points:win ? 3 : 0,goals:win ? 1 : 0,opponentGoals:loss ? 1 : 0)
        }
    }
    func testNetworkBuilderAddsReportedContributionOnlyOnce() throws {
        let value = try SBWHSVReconcile.build(table: rawTable(included:false),games: rawGames(live:true),season:2026,at:now,tableAt:now,gamesAt:now)
        XCTAssertEqual(try SBWHSVMath.summary(value).points,3)
    }
    func testNetworkBuilderDoesNotAddAlreadyIncludedLivePointsAgain() throws {
        let value = try SBWHSVReconcile.build(table: rawTable(included:true),games: rawGames(live:true),season:2026,at:now,tableAt:now,gamesAt:now)
        XCTAssertEqual(try SBWHSVMath.summary(value).points,3)
    }
    func testAsymmetricLiveTableIsRejected() throws {
        var rows = rawTable(included:false); rows[0] = rawTable(included:true)[0]
        XCTAssertThrowsError(try SBWHSVReconcile.build(table:rows,games:rawGames(live:true),season:2026,at:now,tableAt:now,gamesAt:now))
    }
    func testDuplicateFixturesAreRejected() throws {
        var games = try rawGames(live:false); games.append(games[0])
        XCTAssertThrowsError(try SBWHSVReconcile.build(table:rawTable(included:false),games:games,season:2026,at:now,tableAt:now,gamesAt:now))
    }
    func testRankOnlyAdvantageIsNotCalledGap16Advantage() {
        let best = SBWHSVMetric(points:13,gap16:6,gap17:6,gap18:8,best:10,worst:14)
        let other = SBWHSVMetric(points:13,gap16:6,gap17:6,gap18:8,best:11,worst:14)
        let result = SBWHSVVariants(rows:[best,other,other],selected:0)
        XCTAssertEqual(result.tone,.good); XCTAssertEqual(result.explanation,"Günstig · Punkterang")
    }
}


final class HSVPreferencesIsolationTests: XCTestCase, @unchecked Sendable {
    func testBackgroundPreferencesNotificationReachesMainActor() async {
        let received = expectation(description: "MainActor receives background preference notification")
        let token = SBWHSVPreferencesObservation.observe {
            MainActor.preconditionIsolated()
            XCTAssertTrue(Thread.isMainThread)
            received.fulfill()
        }
        defer { token.cancel() }
        await Task.detached {
            NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: nil)
        }.value
        await fulfillment(of: [received], timeout: 3)
    }
    func testCancelledPreferencesObservationReceivesNoBackgroundNotification() async {
        let received = expectation(description: "Cancelled observer stays silent")
        received.isInverted = true
        let token = SBWHSVPreferencesObservation.observe { received.fulfill() }
        token.cancel()
        await Task.detached {
            NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: nil)
        }.value
        await fulfillment(of: [received], timeout: 0.3)
    }
}


final class HSVLowerGap21WidgetTests: XCTestCase {
    private func alternatives() -> SBWHSVVariants {
        let points = [26,24,24,23,22,19,16,16,14,14,14,14,13,13,13,8,8,7]
        let rows = [(3,0),(1,1),(0,3)].map { h,a in
            var changed = points; changed[15] -= 3; changed[4] += h; changed[15] += a
            return SBWHSVMath.metric(changed, hsv: 11)
        }
        return SBWHSVVariants(rows: rows, selected: 2)
    }
    private func cachedSample() -> SBWHSVInput {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let names = (0..<18).map { $0 == 0 ? "Hamburger SV" : "Team \($0)" }
        let table = names.enumerated().map { SBWHSVTeam(name: $0.element, points: 30-$0.offset) }
        let games = (0..<9).map { SBWHSVFixture(id: $0+1, home: names[2*$0], away: names[2*$0+1], kickoff: now.addingTimeInterval(3600), finished: false, homeScore: nil, awayScore: nil, included: nil) }
        return SBWHSVInput(season: 2026, round: 12, at: now, tableAt: now, gamesAt: now, table: table, games: games)
    }
    func testGladbachWinIsSecondaryAndLeverkusenWinPreferred() throws {
        let value = alternatives(); XCTAssertEqual(value.rows.map(\.gap), [6,6,6]); XCTAssertEqual(value.preferred, [0]); XCTAssertEqual(value.tone, .secondary)
    }
    func testReasonNames17AndUnchanged16() throws {
        XCTAssertTrue(alternatives().explanation.contains("Platz 17")); XCTAssertTrue(alternatives().explanation.contains("Platz 16 unverändert"))
    }
    func testDrawIsDecidedAtPlace18() throws {
        let original = alternatives(); let value = SBWHSVVariants(rows: original.rows, selected: 1); XCTAssertEqual(value.tone, .secondary); XCTAssertTrue(value.explanation.contains("Platz 18"))
    }
    func testLastBoundaryHasNoLowerGap() throws {
        XCTAssertTrue(SBWHSVMath.metric(Array(1...18), hsv: 10, boundary: 18).lower.isEmpty)
    }
    func testOldPolicyDefaultsRemainSafetyAnd16() throws {
        let value = SBWHSVPolicy(enabled: true, spoiler: false); XCTAssertEqual(value.effectiveGoal, "safety"); XCTAssertEqual(value.effectiveBoundary, 16)
    }
    func testGoalAndBoundarySurvivePolicyEncoding() throws {
        let value = SBWHSVPolicy(enabled: true, spoiler: false, goal: "climb", boundary: 8); XCTAssertEqual(try JSONDecoder().decode(SBWHSVPolicy.self, from: JSONEncoder().encode(value)), value)
    }
    func testClimbMakesRankDifferencePrimary() throws {
        let a = SBWHSVMetric(points: 14, gap16: 6, gap17: 7, gap18: 9, best: 9, worst: 11, climb: true); let b = SBWHSVMetric(points: 14, gap16: 6, gap17: 7, gap18: 9, best: 9, worst: 12, climb: true); XCTAssertEqual(SBWHSVVariants(rows: [a,b,b], selected: 1).tone, .bad)
    }
    func testLegacyPolicyJSONDefaultsSafely() throws {
        let value = try JSONDecoder().decode(SBWHSVPolicy.self, from: Data(#"{"version":1,"enabled":true,"spoiler":false}"#.utf8)); XCTAssertEqual(value.effectiveGoal, "safety"); XCTAssertEqual(value.effectiveBoundary, 16)
    }
    func testGoalChangesSemanticSnapshotIdentity() throws {
        let old = cachedSample(); var new = old; new.goal = "climb"; XCTAssertNotEqual(old.semanticData(), new.semanticData())
    }
    func testBoundaryChangesSemanticSnapshotIdentity() throws {
        let old = cachedSample(); var new = old; new.boundary = 17; XCTAssertNotEqual(old.semanticData(), new.semanticData())
    }
    func testChangedPolicyRejectsCachedAndNewMismatchedInput() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SBWHSVStore(directory: directory)
        _ = try store.setPolicy(SBWHSVPolicy(enabled: true, spoiler: false))
        try store.setInput(cachedSample()); XCTAssertNotNil(store.input())
        _ = try store.setPolicy(SBWHSVPolicy(enabled: true, spoiler: false, goal: "climb", boundary: 8))
        XCTAssertNil(store.input()); XCTAssertThrowsError(try store.setInput(cachedSample()))
        var new = cachedSample(); new.goal = "climb"; new.boundary = 8; try store.setInput(new); XCTAssertNotNil(store.input())
    }
    func testAll64CrossTargetRankingVectors() throws {
        struct Vector: Decodable { let points: [Int]; let hsv: Int; let boundary: Int; let climb: Bool; let expected: [Int] }
        let vectors = try JSONDecoder().decode([Vector].self, from: Data(#"[{"points":[0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2],"hsv":0,"boundary":1,"climb":false,"expected":[-36,-18,-18,0,-33,-32,-29,-28,-25,-22,-21,-18,-17,-14,-11,-10,-7,-6,-3,-2,0]},{"points":[7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9],"hsv":5,"boundary":2,"climb":true,"expected":[-6,-6,-10,25,-7,-4,-3,0,1,4,7,8,11,12,15,16,18,19,22,23]},{"points":[14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16],"hsv":10,"boundary":3,"climb":false,"expected":[-19,-13,-13,13,-18,-15,-12,-11,-8,-7,-4,-3,-1,0,3,4,7,8,11]},{"points":[21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23],"hsv":15,"boundary":4,"climb":true,"expected":[-18,-18,-27,1,-26,-23,-22,-20,-19,-16,-15,-12,-11,-8,-5,-4,-1,0]},{"points":[28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30],"hsv":2,"boundary":5,"climb":false,"expected":[-15,-12,-12,13,-14,-11,-10,-7,-6,-3,0,1,4,5,8,11,12]},{"points":[35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0],"hsv":7,"boundary":6,"climb":true,"expected":[-17,-17,-25,1,-22,-19,-18,-15,-14,-11,-8,-7,-4,-3,0,1]},{"points":[5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7],"hsv":12,"boundary":7,"climb":false,"expected":[4,-5,-5,26,7,10,11,14,15,18,19,21,22,25,26]},{"points":[12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14],"hsv":17,"boundary":8,"climb":true,"expected":[-11,-11,-5,14,-4,-1,0,2,3,6,7,10,11,14]},{"points":[19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10,21],"hsv":4,"boundary":9,"climb":false,"expected":[7,-5,-5,26,8,11,12,15,16,19,22,23,26]},{"points":[26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28],"hsv":9,"boundary":10,"climb":true,"expected":[-12,-12,-4,14,-3,0,3,4,7,8,11,14]},{"points":[33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35],"hsv":14,"boundary":11,"climb":false,"expected":[-15,-18,-18,2,-12,-11,-8,-5,-4,-1,0]},{"points":[3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5],"hsv":1,"boundary":12,"climb":true,"expected":[-11,-11,1,14,4,5,8,9,11,12]},{"points":[10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12],"hsv":6,"boundary":13,"climb":false,"expected":[-8,-17,-17,2,-7,-4,-3,0,1]},{"points":[17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19],"hsv":11,"boundary":14,"climb":true,"expected":[-5,-5,18,27,19,22,25,26]},{"points":[24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26],"hsv":16,"boundary":15,"climb":false,"expected":[7,-12,-12,15,10,11,14]},{"points":[31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33],"hsv":3,"boundary":16,"climb":true,"expected":[-5,-5,23,27,26,27]},{"points":[1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3],"hsv":8,"boundary":17,"climb":false,"expected":[14,-10,-10,15,15]},{"points":[8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10],"hsv":13,"boundary":18,"climb":true,"expected":[-17,-17,3,3]},{"points":[15,26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17],"hsv":0,"boundary":1,"climb":false,"expected":[-21,-11,-11,15,-18,-17,-14,-11,-10,-7,-6,-3,-2,0,1,4,5,8,9,12,15]},{"points":[22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24],"hsv":5,"boundary":2,"climb":true,"expected":[-17,-17,-30,3,-29,-26,-25,-22,-21,-19,-18,-15,-14,-11,-10,-7,-4,-3,0,1]},{"points":[29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31],"hsv":10,"boundary":3,"climb":false,"expected":[-4,-6,-6,28,-3,-1,0,3,4,7,8,11,14,15,18,19,22,25,26]},{"points":[36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1],"hsv":15,"boundary":4,"climb":true,"expected":[-11,-11,-15,16,-12,-11,-8,-5,-4,-1,0,3,6,7,10,11,14,15]},{"points":[6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8],"hsv":2,"boundary":5,"climb":false,"expected":[1,-4,-4,28,4,5,8,11,12,15,16,19,20,22,23,26,27]},{"points":[13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15],"hsv":7,"boundary":6,"climb":true,"expected":[-10,-10,-8,16,-7,-4,-3,0,1,3,4,7,8,11,12,15]},{"points":[20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22],"hsv":12,"boundary":7,"climb":false,"expected":[-18,-16,-16,4,-16,-15,-12,-11,-8,-7,-4,-1,0,3,4]},{"points":[27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29],"hsv":17,"boundary":8,"climb":true,"expected":[-4,-4,7,29,10,11,14,17,18,21,22,25,28,29]},{"points":[34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36],"hsv":4,"boundary":9,"climb":false,"expected":[-15,-16,-16,4,-14,-11,-10,-7,-4,-3,0,1,4]},{"points":[4,15,26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6],"hsv":9,"boundary":10,"climb":true,"expected":[-4,-4,14,29,15,18,19,22,23,25,26,29]},{"points":[11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13],"hsv":14,"boundary":11,"climb":false,"expected":[3,-10,-10,17,4,6,7,10,11,14,15]},{"points":[18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20],"hsv":1,"boundary":12,"climb":true,"expected":[-4,-4,15,29,16,19,20,23,26,27]},{"points":[25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27],"hsv":6,"boundary":13,"climb":false,"expected":[4,-11,-11,17,7,8,11,12,15]},{"points":[32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34],"hsv":11,"boundary":14,"climb":true,"expected":[-16,-16,-4,5,-1,0,3,4]},{"points":[2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4],"hsv":16,"boundary":15,"climb":false,"expected":[25,-4,-4,30,26,28,29]},{"points":[9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11],"hsv":3,"boundary":16,"climb":true,"expected":[-15,-15,1,5,4,5]},{"points":[16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18],"hsv":8,"boundary":17,"climb":false,"expected":[29,-3,-3,30,30]},{"points":[23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25],"hsv":13,"boundary":18,"climb":true,"expected":[-10,-10,18,18]},{"points":[30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10,21,32],"hsv":0,"boundary":1,"climb":false,"expected":[-6,-4,-4,30,-3,-2,0,1,4,5,8,9,12,15,16,19,20,23,26,27,30]},{"points":[0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2],"hsv":5,"boundary":2,"climb":true,"expected":[-9,-9,-15,18,-14,-11,-10,-7,-4,-3,0,1,4,7,8,11,12,15,16,18]},{"points":[7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9],"hsv":10,"boundary":3,"climb":false,"expected":[-26,-16,-16,6,-23,-22,-19,-18,-15,-12,-11,-8,-7,-4,-3,-1,0,3,4]},{"points":[14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16],"hsv":15,"boundary":4,"climb":true,"expected":[-4,-4,0,31,3,6,7,10,11,14,15,17,18,21,22,25,26,29]},{"points":[21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23],"hsv":2,"boundary":5,"climb":false,"expected":[-21,-15,-15,6,-18,-17,-15,-14,-11,-10,-7,-6,-3,0,1,4,5]},{"points":[28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30],"hsv":7,"boundary":6,"climb":true,"expected":[-3,-3,4,31,7,8,11,12,15,18,19,22,23,26,29,30]},{"points":[35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0],"hsv":12,"boundary":7,"climb":false,"expected":[-4,-9,-9,19,-1,0,3,4,7,10,11,14,15,18,19]},{"points":[5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7],"hsv":17,"boundary":8,"climb":true,"expected":[-14,-14,-12,7,-9,-8,-5,-4,-1,0,2,3,6,7]},{"points":[12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14],"hsv":4,"boundary":9,"climb":false,"expected":[1,-8,-8,19,4,5,7,8,11,12,15,16,19]},{"points":[19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10,21],"hsv":9,"boundary":10,"climb":true,"expected":[-15,-15,-11,7,-8,-7,-4,-3,0,3,4,7]},{"points":[26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17,28],"hsv":14,"boundary":11,"climb":false,"expected":[15,-3,-3,32,18,21,22,25,26,29,32]},{"points":[33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24,35],"hsv":1,"boundary":12,"climb":true,"expected":[-15,-15,-7,7,-6,-3,0,1,4,5]},{"points":[3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31,5],"hsv":6,"boundary":13,"climb":false,"expected":[22,-3,-3,32,23,26,27,29,30]},{"points":[10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1,12],"hsv":11,"boundary":14,"climb":true,"expected":[-8,-8,11,20,14,15,18,19]},{"points":[17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8,19],"hsv":16,"boundary":15,"climb":false,"expected":[0,-15,-15,8,3,6,7]},{"points":[24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15,26],"hsv":3,"boundary":16,"climb":true,"expected":[-9,-9,15,20,16,19]},{"points":[31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22,33],"hsv":8,"boundary":17,"climb":false,"expected":[7,-14,-14,8,8]},{"points":[1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29,3],"hsv":13,"boundary":18,"climb":true,"expected":[-2,-2,33,33]},{"points":[8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36,10],"hsv":0,"boundary":1,"climb":false,"expected":[-28,-14,-14,8,-25,-22,-21,-18,-17,-14,-11,-10,-7,-6,-3,-2,0,1,4,5,8]},{"points":[15,26,0,11,22,33,7,18,29,3,14,25,36,10,21,32,6,17],"hsv":5,"boundary":2,"climb":true,"expected":[-2,-2,0,33,1,4,7,8,11,12,15,16,18,19,22,23,26,27,30,33]},{"points":[22,33,7,18,29,3,14,25,36,10,21,32,6,17,28,2,13,24],"hsv":10,"boundary":3,"climb":false,"expected":[-11,-9,-9,21,-8,-7,-4,-3,-1,0,3,4,7,8,11,14,15,18,19]},{"points":[29,3,14,25,36,10,21,32,6,17,28,2,13,24,35,9,20,31],"hsv":15,"boundary":4,"climb":true,"expected":[-15,-15,-22,9,-20,-19,-16,-15,-12,-11,-8,-5,-4,-1,0,3,6,7]},{"points":[36,10,21,32,6,17,28,2,13,24,35,9,20,31,5,16,27,1],"hsv":2,"boundary":5,"climb":false,"expected":[-7,-8,-8,21,-6,-3,0,1,4,5,8,11,12,15,16,19,20]},{"points":[6,17,28,2,13,24,35,9,20,31,5,16,27,1,12,23,34,8],"hsv":7,"boundary":6,"climb":true,"expected":[-13,-13,-15,9,-14,-11,-8,-7,-4,-3,0,1,3,4,7,8]},{"points":[13,24,35,9,20,31,5,16,27,1,12,23,34,8,19,30,4,15],"hsv":12,"boundary":7,"climb":false,"expected":[11,-2,-2,34,14,15,18,19,21,22,25,26,29,30,33]},{"points":[20,31,5,16,27,1,12,23,34,8,19,30,4,15,26,0,11,22],"hsv":17,"boundary":8,"climb":true,"expected":[-7,-7,2,22,3,6,7,10,11,14,17,18,21,22]},{"points":[27,1,12,23,34,8,19,30,4,15,26,0,11,22,33,7,18,29],"hsv":4,"boundary":9,"climb":false,"expected":[15,-1,-1,34,16,19,22,23,26,27,30,33,34]},{"points":[34,8,19,30,4,15,26,0,11,22,33,7,18,29,3,14,25,36],"hsv":9,"boundary":10,"climb":true,"expected":[-8,-8,4,22,7,8,11,14,15,18,19,22]}]"#.utf8))
        XCTAssertEqual(vectors.count, 64)
        for v in vectors { XCTAssertEqual(SBWHSVMath.metric(v.points, hsv: v.hsv, boundary: v.boundary, climb: v.climb).priority, v.expected) }
    }
}
