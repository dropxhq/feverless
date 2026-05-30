//
//  FeverEpisodeDetector.swift
//  feverless
//

import Foundation

struct FeverEpisode {
    let startDate: Date
    let endDate: Date?
    let isOngoing: Bool

    var duration: TimeInterval {
        Date().timeIntervalSince(startDate)
    }

    var durationString: String {
        let total = Int(duration)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}

struct FeverEpisodeDetector {
    private static let episodeGap: TimeInterval = 24 * 3600

    /// Returns all fever episodes for the given records, ordered chronologically.
    /// Adjacent fever readings with a gap > 24h are split into separate episodes.
    /// The last episode is marked as ongoing if its last fever reading is within 24h of now.
    static func allEpisodes(for records: [DataRecord]) -> [FeverEpisode] {
        let feverReadings: [Date] = records.flatMap { record in
            record.temperatures.compactMap { reading in
                reading.isFever() ? record.timestamp : nil
            }
        }.sorted()

        guard !feverReadings.isEmpty else { return [] }

        // Split into groups: each gap > 24h starts a new episode
        var groups: [[Date]] = [[feverReadings[0]]]
        for i in 1..<feverReadings.count {
            let gap = feverReadings[i].timeIntervalSince(feverReadings[i - 1])
            if gap > episodeGap {
                groups.append([feverReadings[i]])
            } else {
                groups[groups.count - 1].append(feverReadings[i])
            }
        }

        let now = Date()
        return groups.enumerated().map { index, dates in
            let isLast = index == groups.count - 1
            let lastDate = dates.last!
            let ongoing = isLast && now.timeIntervalSince(lastDate) < episodeGap
            return FeverEpisode(
                startDate: dates.first!,
                endDate: ongoing ? nil : lastDate,
                isOngoing: ongoing
            )
        }
    }

    /// Returns the current (ongoing) fever episode for the given records,
    /// or nil if no active episode exists.
    /// Uses 24h gap threshold (unified with allEpisodes).
    static func currentEpisode(for records: [DataRecord]) -> FeverEpisode? {
        let allReadings: [(isFever: Bool, timestamp: Date)] = records.flatMap { record in
            record.temperatures.map { reading in
                (reading.isFever(), record.timestamp)
            }
        }.sorted { $0.timestamp < $1.timestamp }

        // If a normal reading came in after the last fever reading, fever has subsided
        let last = allEpisodes(for: records).last
        guard let episode = last, episode.isOngoing else { return nil }

        // Double check: if a non-fever reading followed the last fever reading, consider ended
        let feverReadings = allReadings.filter { $0.isFever }
        if let lastFever = feverReadings.last,
           let latestReading = allReadings.last,
           !latestReading.isFever,
           latestReading.timestamp > lastFever.timestamp {
            return nil
        }

        return episode
    }
}
