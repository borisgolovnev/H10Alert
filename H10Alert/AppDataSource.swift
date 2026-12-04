//
//  AppDataSource.swift
//  H10ECG
//
//  Created by Boris Golovnev on 19/10/2026.
//

import Foundation
import InfiniteGraph

public protocol AppDataSource : InfiniteGraphDataSource {
    var isLive: Bool { get }
    var pointsPerSecond: CGFloat { get }
}
