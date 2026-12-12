import SwiftUI
import SceneKit

/// Haritadaki araç: Polo'nun 3B modeli (Polo.usdz). Model aracın gidiş yönüne döner ve haritanın
/// eğimine göre yandan/üstten görünür. Konum ve yön PoseTracker'dan saniyede ~30 kez akıcı gelir.
/// Model: metre, +Y yukarı, -Z ileri, orijin zeminde aracın ortası.
struct Polo3DMarker: View {
    /// Aracın ekrana göre yönü (derece): araç yönü − harita yönü
    var yaw: Double
    /// Haritanın eğimi (derece, 0 = tam üstten)
    var pitch: Double
    var size: CGFloat = 78

    var body: some View {
        ZStack {
            // zemin gölgesi
            Ellipse()
                .fill(.black.opacity(0.35))
                .frame(width: size * 0.36, height: size * 0.70)
                .rotationEffect(.degrees(yaw))
                .scaleEffect(x: 1, y: max(0.45, cos(min(pitch, 65) * .pi / 180)))
                .blur(radius: 5)
                .offset(y: size * 0.02)
            if PoloModel.shared.scene != nil {
                PoloSceneView(yaw: yaw, pitch: pitch)
                    .frame(width: size, height: size)
            } else {
                // model yüklenemezse üstten görünüş resmi
                Image("PoloTop")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(height: size * 0.62)
                    .rotationEffect(.degrees(yaw))
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }
}

/// Model bir kez yüklenir, her işaretçi kendi kopyasını kullanır
final class PoloModel {
    static let shared = PoloModel()
    let scene: SCNScene?

    private init() {
        if let url = Bundle.main.url(forResource: "Polo", withExtension: "usdz"),
           let s = try? SCNScene(url: url, options: [.checkConsistency: false]) {
            scene = s
        } else {
            scene = nil
        }
    }

    func makeCarNode() -> SCNNode {
        let car = SCNNode()
        for node in scene?.rootNode.childNodes ?? [] { car.addChildNode(node.clone()) }
        return car
    }
}

private struct PoloSceneView: UIViewRepresentable {
    var yaw: Double
    var pitch: Double

    final class Coordinator {
        let car = SCNNode()
        let camera = SCNNode()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let scene = SCNScene()
        let c = context.coordinator
        c.car.addChildNode(PoloModel.shared.makeCarNode())
        scene.rootNode.addChildNode(c.car)

        let cam = SCNCamera()
        cam.usesOrthographicProjection = true
        cam.orthographicScale = 3.3          // görünen yüksekliğin yarısı (m): 4,1 m araç çerçeveyi doldurur
        cam.zNear = 0.1
        cam.zFar = 50
        c.camera.camera = cam
        scene.rootNode.addChildNode(c.camera)

        // yumuşak ışık: ortam + üstten yönlü ışık
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 520
        ambient.light?.color = UIColor(white: 1, alpha: 1)
        scene.rootNode.addChildNode(ambient)
        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 900
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 6, 0)
        scene.rootNode.addChildNode(sun)

        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.isUserInteractionEnabled = false
        view.rendersContinuously = false
        view.preferredFramesPerSecond = 60
        view.scene = scene
        view.pointOfView = c.camera
        apply(c)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        apply(context.coordinator)
    }

    private func apply(_ c: Coordinator) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0          // akıcılık PoseTracker'dan geliyor
        c.car.eulerAngles.y = -Float(yaw * .pi / 180)
        let p = Float(min(65, max(0, pitch)) * .pi / 180)
        c.camera.position = SCNVector3(0, 0.72 + 9 * cos(p), 9 * sin(p))
        c.camera.eulerAngles = SCNVector3(p - .pi / 2, 0, 0)
        SCNTransaction.commit()
    }
}
