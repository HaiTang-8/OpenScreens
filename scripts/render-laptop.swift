#!/usr/bin/env swift
//
// Draws the read-me's picture of an iPhone Duo stood up like a laptop.
//
//     swift scripts/render-laptop.swift <inner-screen.png> docs/images/duo-laptop.png
//
// The input is a screenshot of the Duo's inner screen with a session open and
// the phone stood up half open, as the Simulator takes it:
//
//     xcrun simctl io "iPhone Duo" screenshot --display=LCD-1 inner-screen.png
//
// For the read-me the session was with the demo server, its desktop made the
// size of the half standing up so that it fills it, as a Mac's does:
//
//     swift run --package-path Packages/OpenScreensKit openscreens-demo-server \
//         --style sunrise --size 2007x1427
//
// Its two halves are laid on a drawn model of the phone, lit and shadowed,
// and the picture is cut to the phone with a little room around it, on a
// transparent ground, so it sits on a light page and a dark one alike.
// Needs a Mac: it draws with SceneKit.

import AppKit
import CoreImage
import Foundation
import SceneKit

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    print("usage: swift scripts/render-laptop.swift <inner-screen.png> <out.png>")
    exit(64)
}
let inputPath = arguments[1]
let outputPath = arguments[2]

/// The finished picture's width; the scene is drawn at twice that and scaled down.
let outputWidth = 1800
let renderSize = CGSize(width: 3600, height: 2250)

let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func bitmap(width: Int, height: Int) -> CGContext {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
              space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

// MARK: - The two halves of the screen

guard let screen = NSImage(contentsOfFile: inputPath)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("Could not read \(inputPath)")
    exit(1)
}
let fold = screen.height / 2
/// The screen is laid out at this many millimetres a pixel, about an iPhone's.
let millimetresPerPixel = 0.06

/// One half of the inner screen, its outer corners rounded and shaded a little
/// where the screen bends at the hinge.
func half(top: Bool) -> CGImage {
    let width = screen.width
    let height = top ? fold : screen.height - fold
    let crop = screen.cropping(to: CGRect(x: 0, y: top ? 0 : fold, width: width, height: height))!
    let context = bitmap(width: width, height: height)
    let w = CGFloat(width), h = CGFloat(height), radius = CGFloat(7.2 / millimetresPerPixel)
    // Core Graphics counts from the bottom: the outer edge of the top half is at
    // y = h, and of the bottom half at y = 0.
    let outline = CGMutablePath()
    if top {
        outline.move(to: CGPoint(x: 0, y: 0))
        outline.addLine(to: CGPoint(x: w, y: 0))
        outline.addArc(tangent1End: CGPoint(x: w, y: h), tangent2End: CGPoint(x: 0, y: h), radius: radius)
        outline.addArc(tangent1End: CGPoint(x: 0, y: h), tangent2End: CGPoint(x: 0, y: 0), radius: radius)
    } else {
        outline.move(to: CGPoint(x: 0, y: h))
        outline.addLine(to: CGPoint(x: w, y: h))
        outline.addArc(tangent1End: CGPoint(x: w, y: 0), tangent2End: CGPoint(x: 0, y: 0), radius: radius)
        outline.addArc(tangent1End: CGPoint(x: 0, y: 0), tangent2End: CGPoint(x: 0, y: h), radius: radius)
    }
    outline.closeSubpath()
    context.addPath(outline)
    context.clip()
    context.draw(crop, in: CGRect(x: 0, y: 0, width: w, height: h))

    let bend = CGGradient(
        colorsSpace: sRGB, colors: [CGColor(gray: 0, alpha: 0.55), CGColor(gray: 0, alpha: 0)] as CFArray,
        locations: [0, 1])!
    let crease = top ? CGPoint(x: 0, y: 0) : CGPoint(x: 0, y: h)
    context.drawLinearGradient(bend, start: crease, end: CGPoint(x: 0, y: top ? 26 : h - 26), options: [])
    if top {
        // The glass catches a little light across the half standing up.
        let sheen = CGGradient(
            colorsSpace: sRGB,
            colors: [CGColor(gray: 1, alpha: 0), CGColor(gray: 1, alpha: 0.07), CGColor(gray: 1, alpha: 0)] as CFArray,
            locations: [0.30, 0.42, 0.62])!
        context.drawLinearGradient(sheen, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])
    }
    return context.makeImage()!
}

// MARK: - The phone, in millimetres

let screenWidth = CGFloat(Double(screen.width) * millimetresPerPixel)
let topScreenHeight = CGFloat(Double(fold) * millimetresPerPixel)
let bottomScreenHeight = CGFloat(Double(screen.height - fold) * millimetresPerPixel)
let bezel: CGFloat = 2.3
let thickness: CGFloat = 4.3
let cornerRadius: CGFloat = 9.5
let hingeCornerRadius: CGFloat = 0.9
let bodyWidth = screenWidth + 2 * bezel
/// The angle between the two halves, a little more than square, as a laptop's lid is.
let openAngle: CGFloat = 102

/// The outline of one half, flat: y = 0 is the hinge, y = depth the outer edge.
func outline(depth: CGFloat) -> NSBezierPath {
    let path = NSBezierPath()
    let left = -bodyWidth / 2, right = bodyWidth / 2
    path.move(to: NSPoint(x: left + hingeCornerRadius, y: 0))
    path.line(to: NSPoint(x: right - hingeCornerRadius, y: 0))
    path.appendArc(from: NSPoint(x: right, y: 0), to: NSPoint(x: right, y: depth), radius: hingeCornerRadius)
    path.appendArc(from: NSPoint(x: right, y: depth), to: NSPoint(x: left, y: depth), radius: cornerRadius)
    path.appendArc(from: NSPoint(x: left, y: depth), to: NSPoint(x: left, y: 0), radius: cornerRadius)
    path.appendArc(from: NSPoint(x: left, y: 0), to: NSPoint(x: right, y: 0), radius: hingeCornerRadius)
    path.close()
    path.flatness = 0.05
    return path
}

let metal: SCNMaterial = {
    let material = SCNMaterial()
    material.lightingModel = .physicallyBased
    material.diffuse.contents = NSColor(srgbRed: 0.80, green: 0.80, blue: 0.81, alpha: 1)
    material.metalness.contents = 1.0
    material.roughness.contents = 0.30
    return material
}()

let blackGlass: SCNMaterial = {
    let material = SCNMaterial()
    material.lightingModel = .physicallyBased
    material.diffuse.contents = NSColor(white: 0.015, alpha: 1)
    material.metalness.contents = 0.0
    material.roughness.contents = 0.18
    return material
}()

/// One half of the phone: glass on its faces, metal around its edges.
func slab(depth: CGFloat) -> SCNNode {
    let shape = SCNShape(path: outline(depth: depth), extrusionDepth: thickness)
    shape.chamferRadius = 0.7
    shape.chamferMode = .both
    // A shape's parts are its front, its back, its sides and its two chamfers.
    shape.materials = [blackGlass, blackGlass, metal, metal, metal]
    return SCNNode(geometry: shape)
}

/// A half of the screen, lit by itself rather than by the room.
func screenPlane(_ image: CGImage, height: CGFloat) -> SCNNode {
    let plane = SCNPlane(width: screenWidth, height: height)
    let material = SCNMaterial()
    material.lightingModel = .constant
    material.diffuse.contents = image
    material.diffuse.mipFilter = .linear
    // The half lying down is seen at a slant; this keeps its keys sharp.
    material.diffuse.maxAnisotropy = 16
    material.transparencyMode = .aOne
    material.blendMode = .alpha
    plane.materials = [material]
    return SCNNode(geometry: plane)
}

let scene = SCNScene()
let phone = SCNNode()
scene.rootNode.addChildNode(phone)

// The half lying down: from the hinge at z = 0 towards the camera, its screen facing up.
let baseDepth = bottomScreenHeight + bezel
let base = slab(depth: baseDepth)
base.eulerAngles.x = .pi / 2
base.position = SCNVector3(0, thickness / 2, 0)
phone.addChildNode(base)
let baseScreen = screenPlane(half(top: false), height: bottomScreenHeight)
baseScreen.eulerAngles.x = -.pi / 2
baseScreen.position = SCNVector3(0, thickness + 0.03, bottomScreenHeight / 2)
phone.addChildNode(baseScreen)

// The half standing up: made lying flat behind the hinge, then turned up about it.
let lid = SCNNode()
lid.position = SCNVector3(0, thickness, 0)
lid.eulerAngles.x = (180 - openAngle) * .pi / 180
phone.addChildNode(lid)
let lidBody = slab(depth: topScreenHeight + bezel)
lidBody.eulerAngles.x = -.pi / 2
lidBody.position = SCNVector3(0, -thickness / 2, 0)
lid.addChildNode(lidBody)
let lidScreen = screenPlane(half(top: true), height: topScreenHeight)
lidScreen.eulerAngles.x = -.pi / 2
lidScreen.position = SCNVector3(0, 0.03, -topScreenHeight / 2)
lid.addChildNode(lidScreen)

// The hinge's spine, behind the crease.
let spine = SCNNode(geometry: SCNCylinder(radius: thickness / 2, height: bodyWidth - 2 * hingeCornerRadius))
spine.geometry?.materials = [metal]
spine.eulerAngles.z = .pi / 2
spine.position = SCNVector3(0, thickness / 2, -thickness * 0.45)
phone.addChildNode(spine)

// Turned a little, so its edge shows.
phone.eulerAngles.y = -22 * .pi / 180

/// The shadow under the phone, as a blurred copy of its footprint: one
/// close and dark, where it touches the table, and one wide and faint.
func footprintShadow(blur: Double, opacity: CGFloat, grow: CGFloat) -> SCNNode {
    let margin = CGFloat(blur * 3) + grow
    let pixelsPerMillimetre: CGFloat = 8
    let width = Int((bodyWidth + 2 * margin) * pixelsPerMillimetre)
    let height = Int((baseDepth + thickness + 2 * margin) * pixelsPerMillimetre)
    let context = bitmap(width: width, height: height)
    let footprint = CGRect(
        x: (margin - grow) * pixelsPerMillimetre, y: (margin - grow) * pixelsPerMillimetre,
        width: (bodyWidth + 2 * grow) * pixelsPerMillimetre, height: (baseDepth + thickness + 2 * grow) * pixelsPerMillimetre)
    context.addPath(CGPath(
        roundedRect: footprint, cornerWidth: cornerRadius * pixelsPerMillimetre,
        cornerHeight: cornerRadius * pixelsPerMillimetre, transform: nil))
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.fillPath()
    let sharp = CIImage(cgImage: context.makeImage()!)
    let blurred = sharp.clampedToExtent()
        .applyingGaussianBlur(sigma: blur * Double(pixelsPerMillimetre))
        .cropped(to: sharp.extent)
    let shadow = CIContext(options: [.workingColorSpace: sRGB]).createCGImage(blurred, from: sharp.extent)!

    let plane = SCNPlane(width: CGFloat(width) / pixelsPerMillimetre, height: CGFloat(height) / pixelsPerMillimetre)
    let material = SCNMaterial()
    material.lightingModel = .constant
    material.diffuse.contents = NSColor.black
    material.transparent.contents = shadow
    material.transparencyMode = .aOne
    material.transparency = opacity
    material.writesToDepthBuffer = false
    plane.materials = [material]
    let node = SCNNode(geometry: plane)
    node.eulerAngles.x = -.pi / 2
    node.position = SCNVector3(0, 0.05, (baseDepth - thickness) / 2)
    node.renderingOrder = -1
    return node
}
phone.addChildNode(footprintShadow(blur: 2.4, opacity: 0.85, grow: 0.4))
phone.addChildNode(footprintShadow(blur: 12, opacity: 0.38, grow: 2))

// MARK: - Light and camera

// A table that shows nothing but the shadows cast on it.
let table = SCNFloor()
table.reflectivity = 0
let tableMaterial = SCNMaterial()
tableMaterial.lightingModel = .shadowOnly
table.materials = [tableMaterial]
let tableNode = SCNNode(geometry: table)
tableNode.renderingOrder = -10
scene.rootNode.addChildNode(tableNode)

let key = SCNLight()
key.type = .directional
key.intensity = 1000
key.castsShadow = true
key.shadowMode = .deferred
key.shadowColor = NSColor(white: 0, alpha: 0.5)
key.shadowRadius = 24
key.shadowSampleCount = 64
key.shadowMapSize = CGSize(width: 4096, height: 4096)
key.orthographicScale = 260
key.zNear = 1
key.zFar = 2000
let keyNode = SCNNode()
keyNode.light = key
// A directional light's shadow is drawn in a box around its own axis, so
// the light is put on a line through the phone rather than anywhere above it.
let lightTarget = SCNVector3(0, 30, 40)
let lightElevation = 50 * Double.pi / 180, lightTurn = 35 * Double.pi / 180
keyNode.position = SCNVector3(
    lightTarget.x + CGFloat(-sin(lightTurn) * cos(lightElevation) * 600),
    lightTarget.y + CGFloat(sin(lightElevation) * 600),
    lightTarget.z + CGFloat(cos(lightTurn) * cos(lightElevation) * 600))
keyNode.look(at: lightTarget)
scene.rootNode.addChildNode(keyNode)

// From behind, for the edges.
let rim = SCNLight()
rim.type = .directional
rim.intensity = 600
let rimNode = SCNNode()
rimNode.light = rim
rimNode.position = SCNVector3(300, 200, -500)
rimNode.look(at: SCNVector3(0, 20, 30))
scene.rootNode.addChildNode(rimNode)

/// A room for the metal to reflect: dark, lit from above, with a strip of
/// light on either side.
func studio() -> CGImage {
    let width = 2048, height = 1024
    let context = bitmap(width: width, height: height)
    context.setFillColor(CGColor(gray: 0.10, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    // Equirectangular: across is all the way round, and the top is straight up.
    let ceiling = CGGradient(
        colorsSpace: sRGB, colors: [CGColor(gray: 0.95, alpha: 1), CGColor(gray: 0.10, alpha: 1)] as CFArray,
        locations: [0, 1])!
    context.drawLinearGradient(
        ceiling, start: CGPoint(x: 0, y: height), end: CGPoint(x: 0, y: height * 6 / 10), options: [])
    for (x, y, w, h, gray) in [(0.18, 0.52, 0.10, 0.26, 0.85), (0.66, 0.50, 0.07, 0.30, 0.65), (0.42, 0.62, 0.16, 0.16, 0.55)] {
        context.setFillColor(CGColor(gray: gray, alpha: 1))
        context.fill(CGRect(x: x * Double(width), y: y * Double(height), width: w * Double(width), height: h * Double(height)))
    }
    return context.makeImage()!
}
scene.lightingEnvironment.contents = studio()
scene.lightingEnvironment.intensity = 1.4
scene.background.contents = NSColor.clear

let camera = SCNCamera()
camera.fieldOfView = 17
camera.zNear = 10
camera.zFar = 5000
let cameraNode = SCNNode()
cameraNode.camera = camera
let lookAt = SCNVector3(0, 34, 22)
let cameraElevation = 27 * Double.pi / 180, cameraDistance = 640.0
cameraNode.position = SCNVector3(
    0, lookAt.y + CGFloat(cameraDistance * sin(cameraElevation)), lookAt.z + CGFloat(cameraDistance * cos(cameraElevation)))
cameraNode.look(at: lookAt)
scene.rootNode.addChildNode(cameraNode)

// MARK: - The picture

let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
renderer.scene = scene
renderer.pointOfView = cameraNode
renderer.autoenablesDefaultLighting = false
let rendered = renderer.snapshot(atTime: 0, with: renderSize, antialiasingMode: .multisampling4X)
guard let drawn = rendered.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("Nothing was drawn")
    exit(1)
}

/// The part of the picture with anything in it, and a little room around that.
func cropped(_ image: CGImage) -> CGImage {
    let context = bitmap(width: image.width, height: image.height)
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
    var top = image.height, bottom = 0, left = image.width, right = 0
    for y in 0..<image.height {
        let row = pixels + y * context.bytesPerRow
        for x in 0..<image.width where row[x * 4 + 3] > 6 {
            top = min(top, y); bottom = max(bottom, y)
            left = min(left, x); right = max(right, x)
        }
    }
    let room = Int(Double(max(right - left, bottom - top)) * 0.04)
    let box = CGRect(
        x: max(0, left - room), y: max(0, top - room),
        width: min(image.width, right + room + 1) - max(0, left - room),
        height: min(image.height, bottom + room + 1) - max(0, top - room))
    return image.cropping(to: box)!
}

let phonePicture = cropped(drawn)
let outputHeight = Int((Double(phonePicture.height) * Double(outputWidth) / Double(phonePicture.width)).rounded())
let scaled = CIImage(cgImage: phonePicture).applyingFilter("CILanczosScaleTransform", parameters: [
    kCIInputScaleKey: Double(outputWidth) / Double(phonePicture.width),
    kCIInputAspectRatioKey: 1.0,
])
let ciContext = CIContext(options: [.workingColorSpace: sRGB])
guard let final = ciContext.createCGImage(scaled, from: CGRect(x: 0, y: 0, width: outputWidth, height: outputHeight)),
      let png = NSBitmapImageRep(cgImage: final).representation(using: .png, properties: [:]) else {
    print("Could not make the picture")
    exit(1)
}
try png.write(to: URL(fileURLWithPath: outputPath))
print("Wrote \(outputPath), \(final.width) × \(final.height)")
