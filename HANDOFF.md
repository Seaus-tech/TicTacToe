# Project Handoff: TicTacToe: NEO-GRID

## Current Git Branch & Status
 M TicTacToe/TicTacToe.xcodeproj/xcuserdata/YashB.xcuserdatad/xcschemes/xcschememanagement.plist
 M TicTacToe/TicTacToe/AppIcon.icon/icon.json
 M TicTacToe/TicTacToe/ContentView.swift
 M TicTacToe/TicTacToe/GameAnimations.swift
?? HANDOFF.md

## Recent Commits
a486abd feat: Add Features 4+5+9 — Chaos powers, Glicko rating/rematch, Achievements
b6ae9fe Merge feature/shareplay-groupactivities
f0fbd84 Merge feature/widgetkit-widgets
cc2ec6e feat(shareplay): GroupActivities transport reusing OnlinePacket encode/decode path
058f9d3 feat(widgets): WidgetKit Lock/Home screen widgets — Win Streak, Daily Puzzle, Boss Campaign
3ec89f3 Merge main into dev (accept all changes from main)
bb8e621 small improvements
c4ef528 small improvements

## Uncommitted Changes (Where Kiro Stopped)
diff --git a/TicTacToe/TicTacToe.xcodeproj/xcuserdata/YashB.xcuserdatad/xcschemes/xcschememanagement.plist b/TicTacToe/TicTacToe.xcodeproj/xcuserdata/YashB.xcuserdatad/xcschemes/xcschememanagement.plist
index 3258444..3aebefc 100644
--- a/TicTacToe/TicTacToe.xcodeproj/xcuserdata/YashB.xcuserdatad/xcschemes/xcschememanagement.plist
+++ b/TicTacToe/TicTacToe.xcodeproj/xcuserdata/YashB.xcuserdatad/xcschemes/xcschememanagement.plist
@@ -12,7 +12,7 @@
 		<key>TicTacToeWidgetsExtension.xcscheme_^#shared#^_</key>
 		<dict>
 			<key>orderHint</key>
-			<integer>13</integer>
+			<integer>8</integer>
 		</dict>
 	</dict>
 	<key>SuppressBuildableAutocreation</key>
diff --git a/TicTacToe/TicTacToe/AppIcon.icon/icon.json b/TicTacToe/TicTacToe/AppIcon.icon/icon.json
index 0f3c38c..9b30c22 100644
--- a/TicTacToe/TicTacToe/AppIcon.icon/icon.json
+++ b/TicTacToe/TicTacToe/AppIcon.icon/icon.json
@@ -51,6 +51,7 @@
             }
           ],
           "fill" : "none",
+          "glass" : true,
           "hidden" : false,
           "image-name" : "6_Winning_Accent.svg",
           "name" : "6_Winning_Accent",
@@ -71,11 +72,6 @@
           "hidden" : true,
           "image-name" : "4_Grid_Cross 2.svg",
           "name" : "4_Grid_Cross 2"
-        },
-        {
-          "hidden" : true,
-          "image-name" : "1_Background 3.svg",
-          "name" : "1_Background 3"
         }
       ],
       "shadow" : {
@@ -107,6 +103,11 @@
           "image-name" : "1_Background_Light.svg",
           "name" : "1_Background_Light"
         },
+        {
+          "hidden" : true,
+          "image-name" : "1_Background 3.svg",
+          "name" : "1_Background 3"
+        },
         {
           "blend-mode" : "normal",
           "fill" : "automatic",
@@ -132,12 +133,28 @@
         "enabled" : true,
         "value" : 0.3
       }
+    },
+    {
+      "layers" : [
+
+      ],
+      "shadow" : {
+        "kind" : "neutral",
+        "opacity" : 0.5
+      },
+      "translucency" : {
+        "enabled" : true,
+        "value" : 0.3
+      }
     }
   ],
   "supported-platforms" : {
     "circles" : [
       "watchOS"
     ],
-    "squares" : "shared"
+    "squares" : [
+      "iOS",
+      "macOS"
+    ]
   }
 }
\ No newline at end of file
diff --git a/TicTacToe/TicTacToe/ContentView.swift b/TicTacToe/TicTacToe/ContentView.swift
index 8bc761e..2b7b15f 100644
--- a/TicTacToe/TicTacToe/ContentView.swift
+++ b/TicTacToe/TicTacToe/ContentView.swift
@@ -67,6 +67,9 @@ struct ContentView: View {
                     .ignoresSafeArea()
 
                 detailContent
+                    .id(selectedSection)                              // #5: force view recreation on section change
+                    .transition(.opacity)
+                    .animation(GameAnimations.sectionCrossfade, value: selectedSection)
             }
             .navigationTitle(title(for: selectedSection ?? .play))
             .toolbar {
@@ -646,6 +649,8 @@ palette: palette
 )
 if game.isChaosMode && !game.isGameOver && !isReviewing {
 chaosPowerUpBar
+    .transition(.move(edge: .top).combined(with: .opacity))
+    .animation(GameAnimations.powerUpBarSlide, value: game.isChaosMode)
 }
 if !isReviewing, let tieHint = game.prediction.tieHintMessage {
 TiePredictionBanner(message: tieHint)
@@ -945,6 +950,11 @@ Image(systemName: "xmark")
 .padding(.horizontal, 14)
 .padding(.vertical, 8)
 .liquidGlassStyle(cornerRadius: 16)
+.transition(.asymmetric(
+    insertion: .move(edge: .bottom).combined(with: .opacity),
+    removal: .move(edge: .bottom).combined(with: .opacity)
+))
+.animation(GameAnimations.bannerSlide, value: game.rematchQueue.isPending)
 }
 }
 .controlSize(.large)
@@ -1007,6 +1017,7 @@ Text(value, format: .number)
 .font(.title2.weight(.bold))
 .monospacedDigit()
 .contentTransition(.numericText())
+.scorePop(value: value)  // #2
 }
 .frame(maxWidth: .infinity)
 .padding(.vertical, 8)
@@ -1925,6 +1936,8 @@ Image(systemName: "shield.fill")
 .frame(maxWidth: .infinity, maxHeight: .infinity)
 .rotationEffect(.degrees(isWinningCell ? -4 : (isHighlighted && dimension <= 5 ? -2.5 : 0)))
 .scaleEffect(isHighlighted && dimension <= 5 ? 1.02 : 1.0)
+.winCelebration(isWinning: isWinningCell, color: !piece.isEmpty ? tokenColor(piece) : .yellow)  // #1
+.botPulse(isActive: isBotConsidering)                                                            // #10
 .animation(GameAnimations.piecePlaceSpring, value: piece)
 .animation(GameAnimations.cellHoverEase, value: isHovering)
 .animation(GameAnimations.botScanEase, value: isBotConsidering)
diff --git a/TicTacToe/TicTacToe/GameAnimations.swift b/TicTacToe/TicTacToe/GameAnimations.swift
index 46b9cac..4e84da5 100644
--- a/TicTacToe/TicTacToe/GameAnimations.swift
+++ b/TicTacToe/TicTacToe/GameAnimations.swift
@@ -3,14 +3,138 @@ import SwiftUI
 typealias AppAnimations = GameAnimations
 
 enum GameAnimations {
-    static let piecePlaceSpring = Animation.spring(response: 0.34, dampingFraction: 0.72)
-    static let cellHoverEase = Animation.easeOut(duration: 0.14)
-    static let botScanEase = Animation.easeInOut(duration: 0.16)
-    static let coinFlipSpring = Animation.spring(response: 0.75, dampingFraction: 0.62)
-    static let coinRevealSpring = Animation.spring(response: 0.45, dampingFraction: 0.72)
+    static let piecePlaceSpring   = Animation.spring(response: 0.34, dampingFraction: 0.72)
+    static let cellHoverEase      = Animation.easeOut(duration: 0.14)
+    static let botScanEase        = Animation.easeInOut(duration: 0.16)
+    static let coinFlipSpring     = Animation.spring(response: 0.75, dampingFraction: 0.62)
+    static let coinRevealSpring   = Animation.spring(response: 0.45, dampingFraction: 0.72)
+
+    // ── New animation constants ────────────────────────────────────────────
+    /// Win-cell celebration pulse (bounce the winning cells)
+    static let winCelebration     = Animation.spring(response: 0.38, dampingFraction: 0.52)
+    /// Score badge pop when value increments
+    static let scorePop           = Animation.spring(response: 0.30, dampingFraction: 0.50)
+    /// Chaos power-up bar slide-in / slide-out
+    static let powerUpBarSlide    = Animation.spring(response: 0.42, dampingFraction: 0.75)
+    /// Rematch / notification banner slide-in
+    static let bannerSlide        = Animation.spring(response: 0.46, dampingFraction: 0.78)
+    /// Navigation detail crossfade
+    static let sectionCrossfade   = Animation.easeInOut(duration: 0.22)
+    /// Status text slide transition
+    static let statusSlide        = Animation.spring(response: 0.36, dampingFraction: 0.80)
+    /// Power-up button arm/disarm highlight
+    static let powerUpArm         = Animation.spring(response: 0.28, dampingFraction: 0.65)
+    /// Ghost / Freeze badge appear
+    static let badgeAppear        = Animation.spring(response: 0.32, dampingFraction: 0.60)
+    /// Achievement row stagger base delay
+    static let achievementBase    = Animation.spring(response: 0.44, dampingFraction: 0.70)
+    /// Bot-thinking cell pulse
+    static let botPulse           = Animation.easeInOut(duration: 0.52).repeatForever(autoreverses: true)
+}
+
+// ============================================================================
+// MARK: - Win-Cell Celebration Modifier  (#1)
+// ============================================================================
+
+/// Pulses scale and applies a brief glow when isWinning turns true.
+struct WinCelebrationModifier: ViewModifier {
+    let isWinning: Bool
+    let color: Color
+    @State private var scale: CGFloat = 1.0
+    @State private var glowOpacity: Double = 0
+
+    func body(content: Content) -> some View {
+        content
+            .scaleEffect(scale)
+            .shadow(color: color.opacity(glowOpacity), radius: 12)
+            .onChange(of: isWinning) { _, winning in
+                guard winning else {
+                    scale = 1.0
+                    glowOpacity = 0
+                    return
+                }
+                withAnimation(GameAnimations.winCelebration) {
+                    scale = 1.18
+                    glowOpacity = 0.85
+                }
+                withAnimation(GameAnimations.winCelebration.delay(0.22)) {
+                    scale = 1.0
+                    glowOpacity = 0.30
+                }
+            }
+    }
+}
+
+// ============================================================================
+// MARK: - Score Pop Modifier  (#2)
+// ============================================================================
+
+/// Briefly scales up a view when its tracked Int value increases.
+struct ScorePopModifier: ViewModifier {
+    let value: Int
+    @State private var scale: CGFloat = 1.0
+
+    func body(content: Content) -> some View {
+        content
+            .scaleEffect(scale)
+            .onChange(of: value) { old, new in
+                guard new > old else { return }
+                withAnimation(GameAnimations.scorePop) { scale = 1.30 }
+                withAnimation(GameAnimations.scorePop.delay(0.14)) { scale = 1.0 }
+            }
+    }
+}
+
+// ============================================================================
+// MARK: - Bot-Thinking Pulse Modifier  (#10)
+// ============================================================================
+
+/// Softly pulses opacity when active, to indicate the bot is considering this cell.
+struct BotPulseModifier: ViewModifier {
+    let isActive: Bool
+    @State private var pulsed: Bool = false
+
+    func body(content: Content) -> some View {
+        content
+            .opacity(isActive ? (pulsed ? 0.45 : 0.85) : 1.0)
+            .onChange(of: isActive) { _, active in
+                if active {
+                    withAnimation(GameAnimations.botPulse) { pulsed = true }
+                } else {
+                    pulsed = false
+                }
+            }
+    }
 }
 
-private struct GravityDropPieceModifier: ViewModifier {
+// ============================================================================
+// MARK: - Convenience extensions
+// ============================================================================
+
+extension View {
+    func gravityDropPiece(isActive: Bool, rowsFallen: Int, cellStep: CGFloat, triggerID: Int) -> some View {
+        modifier(GravityDropPieceModifier(isActive: isActive, rowsFallen: rowsFallen, cellStep: cellStep, triggerID: triggerID))
+    }
+
+    func gravityGlassStretch(isActive: Bool, rowsFallen: Int, triggerID: Int) -> some View {
+        modifier(GravityGlassStretchModifier(isActive: isActive, rowsFallen: rowsFallen, triggerID: triggerID))
+    }
+
+    /// Win-cell celebration pulse + glow (#1)
+    func winCelebration(isWinning: Bool, color: Color) -> some View {
+        modifier(WinCelebrationModifier(isWinning: isWinning, color: color))
+    }
+
+    /// Score value pop-up on increment (#2)
+    func scorePop(value: Int) -> some View {
+        modifier(ScorePopModifier(value: value))
+    }
+
+    /// Bot-thinking cell pulse (#10)
+    func botPulse(isActive: Bool) -> some View {
+        modifier(BotPulseModifier(isActive: isActive))
+    }
+}
     let isActive: Bool
     let rowsFallen: Int
     let cellStep: CGFloat
@@ -53,13 +177,3 @@ private struct GravityGlassStretchModifier: ViewModifier {
             }
     }
 }
-
-extension View {
-    func gravityDropPiece(isActive: Bool, rowsFallen: Int, cellStep: CGFloat, triggerID: Int) -> some View {
-        modifier(GravityDropPieceModifier(isActive: isActive, rowsFallen: rowsFallen, cellStep: cellStep, triggerID: triggerID))
-    }
-
-    func gravityGlassStretch(isActive: Bool, rowsFallen: Int, triggerID: Int) -> some View {
-        modifier(GravityGlassStretchModifier(isActive: isActive, rowsFallen: rowsFallen, triggerID: triggerID))
-    }
-}
