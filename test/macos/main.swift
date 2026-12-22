import AVFoundation

// The one-second fixtures contain an H.264 black frame sequence and silent AAC.
let output = FileManager.default.temporaryDirectory.appendingPathComponent("merged.mp4").path
StreamMerger.mergeStreams(videoPath: "test/macos/video.m4s", audioPath: "test/macos/audio.m4s", outputPath: output) { error in
    if let error = error {
        print(error.localizedDescription)
        exit(1)
    }
    let asset = AVURLAsset(url: URL(fileURLWithPath: output))
    guard asset.tracks(withMediaType: .video).count == 1,
          asset.tracks(withMediaType: .audio).count == 1,
          asset.duration.seconds > 0.9 else {
        print("Expected both media tracks")
        exit(1)
    }
    print("AVFoundation verified video and audio tracks in MP4")
    exit(0)
}
DispatchQueue.main.asyncAfter(deadline: .now() + 40) {
    print("Muxing timed out")
    exit(1)
}
dispatchMain()
