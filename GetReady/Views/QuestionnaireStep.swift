import SwiftUI
import UIKit

struct QuestionnaireStep: View {
    @Bindable var vm: QuestionnaireViewModel
    let isLoading: Bool
    let onBuild: () async -> Void

    var body: some View {
        List {
            ForEach(vm.questions) { question in
                Section(question.text) {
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
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .padding()
            .disabled(!vm.allAnswered || isLoading)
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
            HStack {
                Text(label)
                    .foregroundStyle(isSelected ? .white : .primary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.white)
                        .fontWeight(.semibold)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 12)
            .background(isSelected ? Color.accentColor : Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        .listRowBackground(Color.clear)
    }
}
