import SwiftUI
import UIKit

final class ImageCache {
    static let shared = ImageCache()
    private let mem = NSCache<NSString, UIImage>()
    func get(_ key: String) -> UIImage? { mem.object(forKey: key as NSString) }
    func put(_ key: String, _ img: UIImage) { mem.setObject(img, forKey: key as NSString) }
}

struct RemoteImage<Placeholder: View>: View {
    let url: URL?
    let placeholder: () -> Placeholder
    @State private var img: UIImage?

    init(url: URL?, @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.url = url
        self.placeholder = placeholder
    }

    var body: some View {
        Group {
            if let img = img {
                Image(uiImage: img).resizable().scaledToFit()
            } else {
                placeholder()
            }
        }
        .task(id: url?.absoluteString) {
            guard let url = url else { return }
            let key = url.absoluteString
            if let c = ImageCache.shared.get(key) { img = c; return }
            var req = URLRequest(url: url)
            req.timeoutInterval = 20
            if let got = try? await URLSession.shared.data(for: req), let u = UIImage(data: got.0) {
                ImageCache.shared.put(key, u)
                img = u
            }
        }
    }
}

func shrinkJPEG(_ data: Data, maxSide: CGFloat, quality: CGFloat) -> Data? {
    guard let img = UIImage(data: data) else { return nil }
    let w = img.size.width, h = img.size.height
    guard w > 0, h > 0 else { return nil }
    let k = min(1, maxSide / max(w, h))
    let size = CGSize(width: w * k, height: h * k)
    UIGraphicsBeginImageContextWithOptions(size, false, 1)
    img.draw(in: CGRect(origin: .zero, size: size))
    let out = UIGraphicsGetImageFromCurrentImageContext()
    UIGraphicsEndImageContext()
    return out?.jpegData(compressionQuality: quality)
}
