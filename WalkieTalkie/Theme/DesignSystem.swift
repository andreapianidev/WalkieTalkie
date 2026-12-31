//  DesignSystem.swift
//  WalkieTalkie
//
//  Token design Avo cross-tema. I temi consumano questi token; ogni tema
//  ridefinisce la propria palette, non si hard-codano valori inline.

import SwiftUI

// MARK: - Spacing Scale

enum AppSpacing {
    static let xs: CGFloat  = 8
    static let sm: CGFloat  = 12
    static let md: CGFloat  = 16
    static let xl: CGFloat  = 24
}

// MARK: - Radius Scale

enum AppRadius {
    static let chip: CGFloat  = 8
    static let card: CGFloat  = 14
}

// MARK: - Typography Tokens

enum AppFont {
    static func caption(_ size: CGFloat = 13) -> Font {
        .system(size: size, weight: .regular, design: .default)
    }
}
