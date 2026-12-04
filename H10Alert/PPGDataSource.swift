//
//  PPGDataSource.swift
//  H10ECG
//
//  Created by Boris Golovnev on 17/10/2026.
//

import Foundation
import InfiniteGraph

final class PPGDataSource : AppDataSource {
    
    var data:ECGData
    var streamId:String
    
    var mms:Double = UserDefaults.standard.double(forKey: UserDefaults.Keys.lastUsedMMS)
    var mmmv:Double = UserDefaults.standard.double(forKey: UserDefaults.Keys.lastUsedMMMV)
    
    
    init(data: ECGData, streamId: String) {
        self.data = data
        self.streamId = streamId
    }
    
    func getData(from: Int, to: Int) -> [Int32] {
        //for each tile of the graph we estimate baseline by EMA during lookback window of approx 4s
        let alpha = 0.05
        let leadIn = 160

        let start = max(0, from - leadIn)
        let skip = from - start
        let samples = data.getData(of: streamId, from: start * 4, to: to * 4)
        let frames = samples.count / 4

        var out = [Int32]()
        out.reserveCapacity(max(0, frames - skip))
        var baseline = 0.0

        for f in 0..<frames {
            let i = f * 4
            let ambient = Double(samples[i + 3])
            let x = (Double(samples[i]) + Double(samples[i + 1]) + Double(samples[i + 2])) / 3 + ambient

            if f == 0 { baseline = x }                      // seed with a real sample, not zero
            baseline += alpha * (x - baseline)

            if f >= skip {
                let v = (x - baseline).rounded()
                out.append(Int32(clamping: Int(max(-2e9, min(2e9, v)))))
            }
        }
        return out
    }
    
    var isLive: Bool {
        data.isLive
    }
    
    var numValues: Int {
        data.numValues(of: streamId) / 4
    }
    
    var pointsPerSecond: CGFloat {
        mms * InfiniteGraphView.screenMm
    }
    
    var valuesPerPoint: CGFloat {
        (data.samplesPerSecond(of: streamId) / 4) / self.pointsPerSecond
    }
    
    var valueScale: CGFloat {
        0.02
    }
    
}
