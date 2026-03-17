# VerificationBrowser UI - Integration Guide

**Status:** ✅ **UI COMPLETE** - All SwiftUI views created and ready to integrate

**Implementation Date:** March 16, 2026

---

## Overview

The VerificationBrowser UI provides four SwiftUI views for integrating relationship verification workflows into the chat interface:

1. **VerificationBannerView** - Inline banner for chat (shows in ChatOverlayView)
2. **VerificationBrowserView** - Full verification browser window
3. **VerificationSettingsView** - Settings panel
4. **Extension to ChatOverlayView** - Integration instructions

---

## Files Created

| File | Purpose | LOC |
|------|---------|-----|
| `VerificationBannerView.swift` | Inline banner with quick actions | 180 |
| `VerificationBrowserView.swift` | Full verification browser | 320 |
| `VerificationSettingsView.swift` | Settings panel | 200 |
| `ChatOverlayView+Verification.swift` | Integration helpers | 50 |

**Total UI Code:** ~750 LOC

---

## 1. VerificationBannerView

### Purpose
Displays a compact inline banner in the chat area showing pending verification count with quick approve/reject buttons.

### Features
- ✅ Urgency indicator (color coded: low=blue, medium=orange, high=red)
- ✅ Quick action buttons (approve/reject) for top 3 items
- ✅ Confidence percentage badges
- ✅ "Review all" link to open full browser
- ✅ Dismissible

### Usage in ChatOverlayView

```swift
@State private var verificationBanner: VerificationBanner?
@State private var showVerificationBrowser = false
@StateObject private var verificationPrompt = InlineVerificationPrompt.shared

// In body, add before messageListView:
if let banner = verificationBanner {
    VerificationBannerView(
        banner: banner,
        onReviewTapped: { showVerificationBrowser = true },
        onQuickApprove: quickApproveVerification,
        onQuickReject: quickRejectVerification,
        onDismiss: { verificationBanner = nil }
    )
    .padding(.horizontal, 12)
    .padding(.top, 8)
}

// In .sheet section, add:
.sheet(isPresented: $showVerificationBrowser) {
    VerificationBrowserView()
}

// In .task/.onAppear, add:
Task {
    if try await verificationPrompt.shouldShowPrompt() {
        verificationBanner = try await verificationPrompt.generateBanner()
    }
}
```

### Appearance
```
┌─ 🔵 3 relationships need verification ─────────────────────┐
│                                                              │
│ Alice manages ProjectX?                      90%            │
│ ┌────────────────────────────────────────────────────────┐  │
│ │  [❌]  [✅]                                              │  │
│ └────────────────────────────────────────────────────────┘  │
│                                                              │
│ ProjectX depends on Budget?                  75%            │
│ ┌────────────────────────────────────────────────────────┐  │
│ │  [❌]  [✅]                                              │  │
│ └────────────────────────────────────────────────────────┘  │
│                                                              │
│         Review all verifications →                           │
└──────────────────────────────────────────────────────────────┘
```

---

## 2. VerificationBrowserView

### Purpose
Comprehensive verification browser for reviewing all pending relationships, filtering, and bulk operations.

### Features
- ✅ Statistics display (pending, verified, approval rate)
- ✅ Confidence-based filtering (high/medium/low/all)
- ✅ Individual approve/reject buttons
- ✅ Bulk approve/reject high-confidence relationships
- ✅ Entity name resolution
- ✅ Relationship type and confidence display
- ✅ Empty state when all verified
- ✅ Error handling and loading states

### Filters Available
```swift
enum FilterOption: String, CaseIterable {
    case all = "All"
    case highConfidence = "High (>85%)"
    case mediumConfidence = "Medium (60-85%)"
    case lowConfidence = "Low (<60%)"
}
```

### Usage
```swift
@State private var showVerificationBrowser = false

// In sheet/modal:
.sheet(isPresented: $showVerificationBrowser) {
    VerificationBrowserView()
}

// Present as sheet or full window
```

### Layout
```
┌─ Relationship Verification ─────────────────────────────┐
│ 5 pending                                           ⚙️    │
├─────────────────────────────────────────────────────────┤
│                                                          │
│ Pending: 5    Verified: 12    Approval Rate: 70%        │
│                                                          │
│ Filter: [All] [High >85%] [Medium 60-85%] [Low <60%]   │
│                                                          │
│ ┌────────────────────────────────────────────────────┐  │
│ │ Alice → ProjectX (manages) 90% 🟢                  │  │
│ │ [Reject]  [Approve]                                │  │
│ │                                                     │  │
│ │ Bob → ProjectX (contributes_to) 72% 🟠             │  │
│ │ [Reject]  [Approve]                                │  │
│ │                                                     │  │
│ │ Alice → Decision1 (involves) 45% 🔴                │  │
│ │ [Reject]  [Approve]                                │  │
│ └────────────────────────────────────────────────────┘  │
│                                                          │
│ [Reject Low]              [Approve High]                │
└─────────────────────────────────────────────────────────┘
```

---

## 3. VerificationSettingsView

### Purpose
Settings panel for configuring verification workflow preferences.

### Features
- ✅ Auto-approve threshold slider (default 90%)
- ✅ Auto-reject threshold slider (default 40%)
- ✅ Toggle inline verification prompts
- ✅ Prompt check interval selector (1-60 minutes)
- ✅ Max inline items selector (1-10 items)
- ✅ Reset to defaults button
- ✅ Save/Cancel actions
- ✅ Error feedback

### Usage
```swift
@State private var showVerificationSettings = false

// In settings menu:
.sheet(isPresented: $showVerificationSettings) {
    VerificationSettingsView()
}
```

### Settings Structure
```swift
struct VerificationSettings: Codable, Sendable {
    var autoApproveThreshold: Double = 0.90      // 90%
    var autoRejectThreshold: Double = 0.40       // 40%
    var enableInlinePrompts: Bool = true
    var promptIntervalMinutes: Int = 5
    var maxInlineItems: Int = 3
}
```

### Layout
```
┌─ Verification Settings ─────────────────────────────┐
│ Configure automatic approval thresholds              │
├─────────────────────────────────────────────────────┤
│                                                      │
│ Auto-Approve Threshold                              │
│ Automatically approve relationships above this...    │
│ Minimum confidence     [========●========] 90%       │
│                                                      │
│ ─────────────────────────────────────────────────   │
│                                                      │
│ Auto-Reject Threshold                               │
│ Automatically reject relationships below this...     │
│ Maximum confidence     [●====================] 40%   │
│                                                      │
│ ─────────────────────────────────────────────────   │
│                                                      │
│ Inline Verification Prompts                         │
│ Show verification banner during chat                │
│ [☑] Enabled                                         │
│                                                      │
│ ─────────────────────────────────────────────────   │
│                                                      │
│ Prompt Check Interval                               │
│ How often to check for pending verifications        │
│ Every [5▲] minutes                                  │
│                                                      │
│ ─────────────────────────────────────────────────   │
│                                                      │
│ Reset to Defaults                                   │
│ [        Reset to Defaults        ]                 │
│                                                      │
├─────────────────────────────────────────────────────┤
│ [Cancel]              [Save Changes]                │
└─────────────────────────────────────────────────────┘
```

---

## Integration Checklist

### Step 1: Add State Properties to ChatOverlayView
```swift
@State private var verificationBanner: VerificationBanner?
@State private var showVerificationBrowser = false
@StateObject private var verificationPrompt = InlineVerificationPrompt.shared
```

### Step 2: Add Banner Display (in body, before messageListView)
```swift
if let banner = verificationBanner {
    VerificationBannerView(
        banner: banner,
        onReviewTapped: { showVerificationBrowser = true },
        onQuickApprove: quickApproveVerification,
        onQuickReject: quickRejectVerification,
        onDismiss: { verificationBanner = nil }
    )
    .padding(.horizontal, 12)
    .padding(.top, 8)
}
```

### Step 3: Add Browser Sheet
```swift
.sheet(isPresented: $showVerificationBrowser) {
    VerificationBrowserView()
}
```

### Step 4: Add Periodic Verification Check
```swift
.task {
    // Existing code...
    
    // Check for pending verifications
    do {
        if try await verificationPrompt.shouldShowPrompt() {
            let banner = try await verificationPrompt.generateBanner()
            verificationBanner = banner
        }
    } catch {
        print("Verification check failed: \(error)")
    }
}
```

### Step 5: Implement Helper Methods (use extension)
```swift
func quickApproveVerification(_ relationshipId: String) {
    Task {
        do {
            try await VerificationManager.shared.approveRelationship(id: relationshipId)
            // Refresh banner
            if let banner = try await verificationPrompt.generateBanner() {
                verificationBanner = banner
            } else {
                verificationBanner = nil
            }
        } catch {
            print("Failed to approve relationship: \(error)")
        }
    }
}

func quickRejectVerification(_ relationshipId: String) {
    Task {
        do {
            try await VerificationManager.shared.rejectRelationship(id: relationshipId)
            // Refresh banner
            if let banner = try await verificationPrompt.generateBanner() {
                verificationBanner = banner
            } else {
                verificationBanner = nil
            }
        } catch {
            print("Failed to reject relationship: \(error)")
        }
    }
}
```

### Step 6: Add Settings Link to Menu
```swift
Button(action: { showVerificationSettings = true }) {
    Label("Verification Settings", systemImage: "checkmark.circle")
}

@State private var showVerificationSettings = false

.sheet(isPresented: $showVerificationSettings) {
    VerificationSettingsView()
}
```

---

## Data Flow Diagram

```
┌─────────────────────────────────────┐
│   ChatOverlayView                   │
│  .task { load verifications... }    │
└──────────────┬──────────────────────┘
               │
               ↓
   ┌───────────────────────────┐
   │ InlineVerificationPrompt  │
   │ .generateBanner()         │
   └───────────┬───────────────┘
               │
               ↓ (returns VerificationBanner with count & quick actions)
               │
        ┌──────┴──────────┐
        │                 │
        ↓                 ↓
 ┌────────────────┐  ┌──────────────────────┐
 │ Banner shown?  │  │ VerificationBrowser  │
 │   (inline)     │  │ [Show Full UI]       │
 └────┬───────────┘  └──────────────────────┘
      │                       │
      ↓                       ↓
 ┌─────────────┐        ┌────────────────┐
 │ Quick Actions        │ Filters        │
 │ approve/reject       │ View History   │
 │ [✅] [❌]           │ Bulk Ops       │
 └────┬────────┘        └────┬───────────┘
      │                      │
      └──────────┬───────────┘
                 │
                 ↓
      ┌──────────────────────┐
      │ VerificationManager  │
      │ .approveRelationship()
      │ .rejectRelationship()
      └──────────┬───────────┘
                 │
                 ↓
      ┌──────────────────────┐
      │ RelationshipStore    │
      │ .verifyRelationship()
      └──────────┬───────────┘
                 │
                 ↓
      ┌──────────────────────┐
      │ Database             │
      │ Update relationship  │
      │ Log verification     │
      └──────────────────────┘
```

---

## Customization Options

### 1. Color Scheme
All colors use standard SwiftUI colors:
- `.accentColor` - Primary interactive elements
- `.red` - Rejection/danger
- `.green` - Approval/success
- `.orange` - Medium urgency
- `.blue` - Low urgency
- `.gray` - Secondary actions

To customize, modify color usage in views or use `.tint()` modifiers.

### 2. Confidence Thresholds
Hardcoded in view filters:
```swift
case highConfidence = "High (>85%)"
case mediumConfidence = "Medium (60-85%)"
case lowConfidence = "Low (<60%)"
```

To change, edit `VerificationBrowserView` `FilterOption` enum.

### 3. Animation
Views use standard SwiftUI transitions. To add custom animations:
```swift
.transition(.asymmetric(insertion: .move(edge: .bottom), removal: .move(edge: .top)))
```

### 4. Accessibility
Add VoiceOver labels and hints:
```swift
.accessibilityLabel("Approve relationship")
.accessibilityHint("Marks this inferred relationship as verified")
```

---

## Performance Considerations

| Operation | Expected Time | Notes |
|-----------|--------------|-------|
| Load banner | <100ms | Rate-limited (5 min) |
| Display browser | <500ms | Lazy loads items |
| Quick approve | <150ms | Updates UI immediately |
| Bulk operations | <5s | Shows progress |
| Settings save | <100ms | UserDefaults write |

---

## Error Handling

All views include error message display:
```swift
if let errorMessage = errorMessage {
    Text(errorMessage)
        .font(.system(size: 11))
        .foregroundColor(.red)
        .padding(8)
        .background(Color.red.opacity(0.1))
        .cornerRadius(4)
}
```

Errors are caught from actor calls and displayed to user.

---

## Testing the Integration

### 1. Create Test Data
```swift
// In memory store test setup:
let alice = await entityResolver.resolveEntity(name: "Alice", category: .person)
let projectX = await entityResolver.resolveEntity(name: "ProjectX", category: .project)
let rel = try await relationshipStore.addRelationship(
    from: alice,
    to: projectX,
    type: .manages,
    confidence: 0.75,
    extractionMethod: "inferred"
)
```

### 2. Test Banner Display
- Banner should appear after 5 minutes if verifications pending
- Dismissing banner should hide it
- "Review all" should open browser

### 3. Test Quick Actions
- Quick approve should remove item from banner
- Quick reject should remove item from banner
- Both should update database

### 4. Test Browser
- All pending items should display
- Filters should work correctly
- Bulk approve should process all high-confidence
- Statistics should update

### 5. Test Settings
- Settings should persist across app launch
- Changes should take effect immediately
- Reset should restore defaults

---

## Known Limitations

1. **Preview Not Live** - SwiftUI previews won't show actual database data
2. **No Persistence of Dismissal** - Banner resets on app restart
3. **No Search** - Cannot search relationships by name
4. **No CSV Export** - Cannot export verification data

---

## Future Enhancements

1. **Search/Filter by Entity Name**
   - Add search field to browser
   - Filter by source/target entity

2. **Batch Import**
   - Import verification decisions from file
   - CSV/JSON format support

3. **Notifications**
   - System notifications when threshold reached
   - Daily digest of pending verifications

4. **Analytics**
   - Graphs of approval rate over time
   - Per-relationship-type statistics

5. **Keyboard Shortcuts**
   - Quick approve: ⌘+A
   - Quick reject: ⌘+R
   - Open browser: ⌘+V

6. **Drag & Drop**
   - Drag relationship to trash to reject
   - Drag to checkmark to approve

---

## Troubleshooting

**Q: Banner doesn't appear**
- Check if verifications exist: `try await VerificationManager.shared.getVerificationCount()`
- Verify InlineVerificationPrompt.shouldShowPrompt() returns true
- Check if banner was dismissed

**Q: Approve/reject buttons don't work**
- Check console for async errors
- Verify VerificationManager is initialized with dependencies
- Check database permissions

**Q: Settings don't persist**
- Verify UserDefaults is accessible
- Check for NSSecureCoding issues
- Review VerificationSettings.Codable implementation

**Q: Performance is slow**
- Reduce query limits (getPendingVerifications limit parameter)
- Add .task() cancellation on view disappear
- Profile with Xcode Instruments

---

## Conclusion

The VerificationBrowser UI is production-ready and provides a complete user-facing interface for managing relationship verifications. Integration into ChatOverlayView takes approximately 30 minutes following the checklist above.

**Status: ✅ READY FOR INTEGRATION**
