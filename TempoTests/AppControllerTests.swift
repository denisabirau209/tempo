import Testing
@testable import Tempo

@MainActor
struct AppControllerTests {
    // Under tests, AppController uses an in-memory database and tracks nothing.
    let controller = AppController(clock: FakeClock(time(10)), loginItems: FakeLoginItemService())

    @Test func categoriesStartClosed() {
        #expect(controller.expandedCategories.isEmpty)
    }

    @Test func clickingACategoryOpensItAndClickingAgainClosesIt() {
        controller.toggle(.university)
        #expect(controller.expandedCategories == [.university])
        controller.toggle(.university)
        #expect(controller.expandedCategories.isEmpty)
    }

    @Test func severalCategoriesCanBeOpenAtOnce() {
        controller.toggle(.university)
        controller.toggle(.design)
        #expect(controller.expandedCategories == [.university, .design])

        controller.toggle(.university)
        #expect(controller.expandedCategories == [.design])
    }
}
