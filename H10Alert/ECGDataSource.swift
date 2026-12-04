//
//  ECGDataDataSource.swift
//  H10ECG
//
//  Created by Boris Golovnev on 14/10/2026.
//

import Foundation
import InfiniteGraph

final class ECGDataSource : AppDataSource {
    
    var data:ECGData
    var streamId:String
    var mms:Double = UserDefaults.standard.double(forKey: UserDefaults.Keys.lastUsedMMS)
    var mmmv:Double = UserDefaults.standard.double(forKey: UserDefaults.Keys.lastUsedMMMV)
    
    init(data: ECGData, streamId: String) {
        self.data = data
        self.streamId = streamId
    }
    
    func getData(from: Int, to: Int) -> [Int32] {
        data.getData(of:streamId, from: from, to: to)
    }
    
    var isLive: Bool {
        data.isLive
    }
    
    var numValues: Int {
        data.numValues(of: streamId)
    }
    
    var pointsPerSecond: CGFloat {
        mms * InfiniteGraphView.screenMm
    }
    
    var valuesPerPoint: CGFloat {
        data.samplesPerSecond(of: streamId) / self.pointsPerSecond
    }
    
    var valueScale: CGFloat {
        InfiniteGraphView.screenMm * mmmv / 1000.0
    }
    
}
