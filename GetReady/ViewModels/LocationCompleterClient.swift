// GetReady/ViewModels/LocationCompleterClient.swift
import Foundation
import MapKit

// MARK: - Value type (replaces MKLocalSearchCompletion in public API)

struct LocationSuggestion: Hashable, Sendable, Identifiable {
    let title: String
    let subtitle: String
    var id: String { "\(title)|\(subtitle)" }
}

// MARK: - Protocol (enables test injection of MKLocalSearchCompleter)

@MainActor
protocol LocationCompleterClient: AnyObject {
    /// Called by the client whenever suggestions change (new results or error/empty).
    var onSuggestionsChanged: (([LocationSuggestion]) -> Void)? { get set }

    /// Forward the user's current search text to the completer.
    func updateQuery(_ fragment: String)

    /// Request location permission (for region-biasing autocomplete results).
    func requestLocationPermission()
}
