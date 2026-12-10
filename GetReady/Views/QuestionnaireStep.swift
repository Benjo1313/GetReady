import SwiftUI
import UIKit

struct QuestionnaireStep: View {
    @Bindable var vm: QuestionnaireViewModel
    let isLoading: Bool
    let onBuild: () async -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.xl) {
                GetReadyProgressHeader(step: 3, total: 4)
                    .frame(maxWidth: .infinity)

                Text("A few quick details")
                    .font(.largeTitle.bold())

                ForEach(vm.questions) { question in
                    GetReadyCard {
                        VStack(alignment: .leading, spacing: GetReadyTheme.Spacing.md) {
                            Text(question.text)
                                .font(.headline)

                            LazyVGrid(
                                columns: [
                                    GridItem(.adaptive(minimum: 130), spacing: GetReadyTheme.Spacing.sm),
                                ],
                                spacing: GetReadyTheme.Spacing.sm
                            ) {
                                ForEach(question.options) { option in
                                    OptionChip(
                                        label: option.label,
                                        isSelected: vm.selectedAnswers[question.id]?.id == option.id
                                    ) {
                                        vm.select(option: option, for: question)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, GetReadyTheme.Spacing.lg)
            .padding(.bottom, 96)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await onBuild() }
            } label: {
                Group {
                    if isLoading {
                        ProgressView()
                    } else {
                        Text("Build My Schedule")
                    }
                }
            }
            .buttonStyle(GetReadyPrimaryButtonStyle())
            .padding(.horizontal, GetReadyTheme.Spacing.lg)
            .padding(.vertical, GetReadyTheme.Spacing.sm)
            .background(.ultraThinMaterial)
            .disabled(!vm.allAnswered || isLoading)
            .accessibilityValue("\(vm.selectedAnswers.count) of \(vm.questions.count) answered")
        }
    }
}

// MARK: - Option Chip

private struct OptionChip: View {
    let label: String
    let isSelected: Bool
    let onTap: () -> Void
    private let feedbackGenerator = UISelectionFeedbackGenerator()

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                onTap()
            }
            feedbackGenerator.selectionChanged()
        } label: {
            GetReadyChoiceChip(label: label, isSelected: isSelected)
        }
        .buttonStyle(.plain)
    }
}
