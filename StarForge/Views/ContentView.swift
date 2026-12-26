import SwiftUI

enum ActiveBattleRoute: Identifiable {
    case skirmish(id: UUID, setup: SkirmishSetup)
    case campaign(id: UUID, mission: CampaignMission)

    var id: UUID {
        switch self {
        case .skirmish(let id, _): return id
        case .campaign(let id, _): return id
        }
    }
}

struct ContentView: View {
    @ObservedObject private var store = ProgressStore.shared
    @State private var activeBattle: ActiveBattleRoute? = nil

    var body: some View {
        ZStack {
            if let route = activeBattle {
                switch route {
                case .skirmish(let id, let setup):
                    BattleScreenView(
                        skirmish: setup,
                        onExitToMenu: { activeBattle = nil },
                        onRestart: { activeBattle = .skirmish(id: UUID(), setup: setup) }
                    )
                    .id(id)

                case .campaign(let id, let mission):
                    BattleScreenView(
                        mission: mission,
                        onExitToMenu: { activeBattle = nil },
                        onRestart: { activeBattle = .campaign(id: UUID(), mission: mission) },
                        onNextMission: { next in activeBattle = .campaign(id: UUID(), mission: next) }
                    )
                    .id(id)
                }
            } else {
                TitleMenuView(
                    onStartSkirmish: { setup in
                        activeBattle = .skirmish(id: UUID(), setup: setup)
                    },
                    onStartMission: { mission in
                        activeBattle = .campaign(id: UUID(), mission: mission)
                    }
                )
            }
        }
        .preferredColorScheme(.dark)
    }
}
