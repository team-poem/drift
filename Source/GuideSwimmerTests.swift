#if DRIFT_TEST
  import AppKit
  import QuartzCore

  extension SwiftWhale {
    // A fin can pass through the transparent corner of another sprite.
    // Compare just the pixels they actually paint in the shared area.
    private func sharedPixels(_ a: GuideSwimmer, _ b: GuideSwimmer) -> Int {
      let overlap = swimmerBounds(a.frame, a.pitch).intersection(swimmerBounds(b.frame, b.pitch))
        .integral
      guard !overlap.isEmpty else { return 0 }
      let width = Int(overlap.width) * 2
      let height = Int(overlap.height) * 2
      func mask(_ swimmer: GuideSwimmer) -> CGContext {
        let ctx = CGContext(
          data: nil, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .none
        let f = swimmer.frame
        ctx.scaleBy(x: 2, y: 2)
        ctx.translateBy(x: f.midX - overlap.minX, y: f.midY - overlap.minY)
        ctx.rotate(by: swimmer.pitch)
        ctx.draw(
          swimmer.sprite,
          in: CGRect(x: -f.width / 2, y: -f.height / 2, width: f.width, height: f.height))
        return ctx
      }
      let left = mask(a)
      let right = mask(b)
      return withExtendedLifetime((left, right)) {
        let p = left.data!.assumingMemoryBound(to: UInt8.self)
        let q = right.data!.assumingMemoryBound(to: UInt8.self)
        var shared = 0
        for i in stride(from: 3, to: width * height * 4, by: 4) where p[i] > 127 && q[i] > 127 {
          shared += 1
        }
        return shared
      }
    }

    // Compare the same pod and clock on two paths. All travel belongs to
    // the lead whale, including large changes in speed and vertical motion.
    private func verifyFormation() {
      let cruiser = SwiftWhale()
      defer { cruiser.prefs.removePersistentDomain(forName: cruiser.testDomain) }
      cruiser.displays = displays
      cruiser.growing = true
      cruiser.party = party
      cruiser.journey = journey
      let box = CGRect(x: 280, y: 300, width: 112, height: 60)
      func delta(_ frames: CGRect, _ base: CGRect) -> CGPoint {
        CGPoint(x: frames.midX - base.midX, y: frames.midY - base.midY)
      }
      func distance(_ p: CGPoint, _ q: CGPoint = .zero) -> Double {
        hypot(p.x - q.x, p.y - q.y)
      }
      partner = -1
      var fronts = Set<Int>()
      var cross = Set<Bool>()
      var frontFrames = Set<Int>()
      for frame in 0...390 {
        let t = 50 + Double(frame) / 30
        let moving = box.offsetBy(dx: 53 * (t - 50) + 58 * sin(t), dy: 86 * cos(t * 2))
        swimmingPose.yaw = limit((t - 54) / 1.8, 0, 1)
        cruiser.swimmingPose = swimmingPose
        updateBuddy(moving, t, 0)
        cruiser.updateBuddy(box, t, 0)
        let ray = guideSwimmers.first { $0.id == 2 }!
        let clown = guideSwimmers.first { $0.id == 3 }!
        cross.insert(ray.frame.midX < clown.frame.midX)
        for (a, b) in zip(guideSwimmers, cruiser.guideSwimmers) {
          let off = delta(a.frame, moving)
          precondition(distance(off) < 89)
          precondition(distance(off, delta(b.frame, box)) < 0.01)
          if abs(a.yaw - 0.5) < 0.012 {
            fronts.insert(a.id)
            frontFrames.insert(frame)
          }
        }
      }
      precondition(cross.count == 2 && fronts.count == 7 && frontFrames.count > 3)
      // Isolate the reaction to a move from the translation of the body.
      for species in 0...5 {
        var peaks = [Double](repeating: 0, count: 7)
        let duration = actionDuration(species, true)
        kind = species
        var previous = [CGPoint]()
        var step = 0.0
        var closest = 999.0
        var settle = 0.0
        var overlaps = 0
        for frame in -30...Int((duration + 1.5) * 60) {
          let elapsed = Double(frame) / 60
          game = (0...duration).contains(elapsed) ? 4 : 0
          let t = 80 + Double(species) * 10 + elapsed
          let pose = actionPose(kind, elapsed, turnSign, true)
          pitch = game == 4 ? pose.pitch * (signatureHeight(kind) < 0 ? -1 : 1) : 0
          cruiser.pitch = pitch
          updateBuddy(box, t, elapsed)
          cruiser.updateBuddy(box, t, elapsed)
          var relative = [CGPoint]()
          for (a, b) in zip(guideSwimmers, cruiser.guideSwimmers) {
            let off = delta(a.frame, box)
            let change = distance(off, delta(b.frame, box))
            precondition(distance(off) < 89)
            if previous.count == 7 { step = max(step, distance(off, previous[relative.count])) }
            relative.append(off)
            closest = min(closest, distance(off))
            peaks[a.id] = max(peaks[a.id], change)
            if elapsed >= duration + 1.25 { settle = max(settle, change) }
          }
          for (i, a) in guideSwimmers.enumerated() {
            for b in guideSwimmers.prefix(i) {
              overlaps = max(overlaps, sharedPixels(a, b))
            }
          }
          previous = relative
        }
        precondition(peaks.allSatisfy { $0 > 5 }, "Missed response to \(signatureName(species))")
        precondition(
          closest > 30 && settle < 0.5, "Failed to regroup after \(signatureName(species))")
        precondition(step < 3, "Sudden movement during \(signatureName(species))")
        // Allow a fin tip to brush a neighbor (up to four square points at 2x).
        precondition(overlaps <= 16, "Overlap during \(signatureName(species)): \(overlaps) pixels")
        print(
          String(
            format: "%@, largest step %.2f pt, overlap %d pixels, regrouped",
            signatureName(species), step, overlaps))
      }
      partner = 0
      pitch = 0
      let simple = CGRect(x: 180, y: 170, width: 68, height: 36)
      var bank = 0.0
      game = 4
      kind = 3
      for frame in 0...110 {
        let t = Double(frame) / 30
        swimmingPose.yaw = max(0, 1 - t / 1.8)
        updateBuddy(simple, 150 + t, t)
        bank = max(bank, abs(companionPitch))
        precondition(distance(delta(companionBox, simple)) < 57)
        precondition(guideSwimmers.allSatisfy { distance(delta($0.frame, simple)) < 57 })
      }
      precondition(bank > 0.15 && companionPose.yaw < 0.01)
      game = 0
      // Motion reduction keeps guide animals with the whale but removes
      // the excursions and banks.
      quietPod = true
      updateBuddy(box, 200, 0)
      let still = guideSwimmers.map(\.frame)
      updateBuddy(box, 210, 0)
      for (swimmer, initial) in zip(guideSwimmers, still) {
        precondition(swimmer.pitch == 0 && distance(delta(swimmer.frame, initial)) < 0.001)
      }
      quietPod = false
      kind = journey.whale.species
      guideSwimmers.removeAll()
      swimmingPose = Swimming()
    }

    private func verifyFriendVisit(_ box: CGRect) {
      let previousIdle = inputIdle
      inputIdle = true
      defer { inputIdle = previousIdle }
      partner = -1
      journey.setCompanion(3)
      var largest = 0.0
      for facing in [true, false] {
        resetParty()
        guideSwimmers.removeAll()
        swimmingPose = Swimming(right: facing)
        let dt = 1.0 / 30
        var previous: CGPoint?
        var minX = 0.0, maxX = 0.0, angle = 0.0, nod = 0.0
        for n in 1...(30 * 54) {
          let t = dt * Double(n)
          let interrupted = t >= 49
          let last = socialSwim
          partyClock(&party, interrupted ? 0 : t, 0, dt)
          updateCompany(box, t, 0, dt)
          if interrupted {
            precondition(socialSwim.nod == 0)
            if !guideSwimmers.isEmpty {
              precondition(last.mode != 0 && socialSwim.elapsed == last.elapsed)
            }
          }
          guard let visitor = guideSwimmers.first else { continue }
          precondition(guideSwimmers.count == 1 && visitor.id == 3)
          let p = CGPoint(x: visitor.frame.midX - box.midX, y: visitor.frame.midY - box.midY)
          precondition(hypot(p.x, p.y) < 89)
          if let q = previous {
            largest = max(largest, hypot(p.x - q.x, p.y - q.y))
            if t > 24 && t < 35 {
              angle += atan2(q.x * p.y - q.y * p.x, q.x * p.x + q.y * p.y)
            }
          }
          if t < 10 {
            minX = min(minX, p.x)
            maxX = max(maxX, p.x)
          }
          nod = max(nod, abs(socialSwim.nod))
          previous = p
        }
        precondition(maxX - minX > 35 && abs(angle) > 4.4 && nod > 0.07)
        precondition(guideSwimmers.isEmpty && socialSwim.mode == 0)
      }
      precondition(largest < 5)
      resetParty()
      guideSwimmers.removeAll()
      swimmingPose = Swimming()
      journey.setAllCompanions(true)
      print(String(format: "Friend pass, orbit and response on both sides, largest step %.2f pt", largest))
    }

    private func verifySwimMemory() {
      var visitors = SwimParty(), exchange = SchoolCycle()
      visitors.idle = 5
      partyGather(&visitors, 1, 1, 0, 1)
      precondition(schoolArrivals(&visitors, 1) == 1 && schoolArrivals(&visitors, 1) == 0)
      schoolVisit(&visitors, 0, 3)
      schoolStep(&exchange, &visitors, 0, 1, 0.03, 1)
      precondition(exchange.mode == SchoolDuet)
      partyClock(&visitors, 0, 1, 0.03)
      partyGather(&visitors, 1, 0, 0, 1)
      schoolStep(&exchange, &visitors, 0, 1, 0.03, 0)
      precondition(exchange.mode == 0 && exchange.nod == 0)
      visitors.idle = 6.96
      partyGather(&visitors, 128, 1, 0, 1)
      schoolVisit(&visitors, 7, 1)
      schoolLesson(&exchange, &visitors, 1, 1)
      let first = exchange.nod
      schoolVisit(&visitors, 7, 7)
      schoolLesson(&exchange, &visitors, 1, 1)
      precondition(exchange.nod > first && exchange.nod > 0.13)
      precondition(schoolAnniversary(29) == 0 && schoolAnniversary(30) == 1)
      precondition(schoolAnniversary(100) == 2 && schoolAnniversary(365) == 3)
      precondition(schoolAnniversaryBeat(3, 0) == 0 && schoolAnniversaryBeat(3, 17) == 0)
    }

    func verifyGuideSwimmers() {
      verifySwimMemory()
      let swim = SwiftWhale()
      defer { swim.prefs.removePersistentDomain(forName: swim.testDomain) }
      var day = Date()
      swim.journey = Journey(prefs: swim.prefs, clock: { day })
      let j = swim.journey
      j.begin()
      swim.growing = true
      for _ in 0..<24 {
        j.tokens("Codex", 1_500_000, 0)
        day = Calendar.current.date(byAdding: .day, value: 1, to: day)!
      }
      precondition(j.equippedCompanions.isEmpty)
      j.setAllCompanions(true)
      precondition(j.equippedCompanions == Journey.discoveryOrder && j.canAdopt)
      j.adopt("Pip", species: 3)
      swim.partner = 0
      let tabs = DriftTabs(swim)
      tabs.open(.map)
      tabs.open(.guide)
      let guide = tabs.page as! MenuSheet
      func click(_ id: String) {
        let b = guide.controls[id]!
        precondition(b.isEnabled && b.sendAction(b.action, to: b.target))
      }
      swim.growing = false
      tabs.update()
      precondition(guide.controls["friend1"]?.isEnabled == false)
      swim.growing = true
      tabs.update()
      click("friend1")
      precondition(!j.equippedCompanions.contains(1) && j.equippedCompanions.count == 6)
      precondition(!guide.controls["friend1"]!.emphasized && swim.partner == 0)
      click("friend1")
      precondition(j.equippedCompanions == Journey.discoveryOrder)
      let log = Logbook(swim)
      swim.logbook = log
      log.tabs.selectedSegment = 2
      log.switchPage()
      func press(_ action: Selector) {
        let button = log.root.subviews.compactMap { $0 as? NSButton }.first { $0.action == action }!
        precondition(button.isEnabled && button.sendAction(button.action, to: button.target))
      }
      let card = WhaleCard(swim, totals: false, tools: false)
      let group = card.png()!
      let bitmap = NSBitmapImageRep(data: group)!
      precondition(bitmap.pixelsWide == 960 && bitmap.pixelsHigh == 1000)
      try! group.write(to: URL(fileURLWithPath: "test-friends-card.png"))
      press(#selector(Logbook.toggleAllCompanions))
      precondition(group != card.png()!)
      precondition(j.equippedCompanions.isEmpty && swim.partner == 0)
      press(#selector(Logbook.companion(_:)))
      precondition(j.equippedCompanions == [3] && swim.partner == 0)
      press(#selector(Logbook.toggleAllCompanions))
      precondition(j.equippedCompanions == Journey.discoveryOrder && swim.partner == 0)
      precondition(group == card.png()!)

      swim.displays = [0, 1024].map { x in
        let screen = CGRect(x: x, y: 0, width: 1024, height: 768)
        return Display(frame: screen, safe: screen)
      }
      swim.physical = swim.displays
      swim.windows = [nil, nil]
      swim.bait.offscreen = true
      let frame = CGRect(x: 380, y: 300, width: 112, height: 60)
      swim.inputIdle = true
      swim.party.seed = 517
      var t = 0.0
      func tick(_ seconds: Double, clear: Bool = true) {
        for _ in 0..<Int(round(seconds * 30)) {
          let dt = 1.0 / 30
          t += dt
          partyClock(&swim.party, swim.inputIdle ? t : 0, swim.deadline > 0 ? 1 : 0, dt)
          swim.updateCompany(frame, t, 0, dt, clear: clear)
          precondition(swim.guideSwimmers.allSatisfy { j.equippedCompanions.contains($0.id) })
        }
      }
      tick(2.9)
      precondition(swim.companionImage == nil && swim.guideSwimmers.isEmpty)
      tick(1.1)
      precondition(swim.companionImage != nil && swim.guideSwimmers.isEmpty)
      swim.partner = -1
      tick(1)
      precondition(swim.companionImage == nil && swim.guideSwimmers.count == 1)
      let lead = swim.guideSwimmers[0].id
      for (when, count) in [(9.9, 1), (10.1, 2), (19.9, 2), (20.1, 3), (39.9, 3), (40.1, 4), (41.7, 7)] {
        tick(when - t)
        precondition(swim.guideSwimmers.count == count && swim.guideSwimmers.contains { $0.id == lead })
      }
      tick(0.3, clear: false)
      precondition(swim.guideSwimmers.isEmpty)
      tick(1)
      precondition(swim.guideSwimmers.count == 7)
      swim.inputIdle = false
      tick(0.3)
      precondition(swim.guideSwimmers.isEmpty && swim.party.mask == 0)
      swim.inputIdle = true
      tick(3.1)
      precondition(swim.guideSwimmers.count == 1 && swim.guideSwimmers[0].id != lead)
      swim.deadline = 600
      tick(1)
      precondition(swim.guideSwimmers.isEmpty && swim.party.idle == 0)
      swim.deadline = 0
      swim.party.idle = 299.9
      t = 300
      tick(3.2)
      precondition(swim.resting && swim.party.rest == 1 && swim.guideSwimmers.count == 7)
      swim.inputIdle = false
      tick(0.6)
      precondition(!swim.resting && swim.party.rest == 0 && swim.guideSwimmers.isEmpty)
      swim.verifyFriendVisit(frame)
      swim.partner = 0
      // Offscreen snapshots deliberately render every layer, including the second whale.
      swim.party.idle = 42
      partyGather(&swim.party, 127, 1, 0, 1)
      swim.verifyFormation()
      let box = CGRect(x: 380, y: 300, width: 112, height: 60)
      var maxOverlap = 0
      for frame in 0...90 {
        let t = 30 + Double(frame) / 30
        swim.swimmingPose.yaw = Double(frame) / 90
        swim.updateBuddy(box, t, 0)
        precondition(swim.guideSwimmers.map(\.id) == Journey.discoveryOrder)
        precondition(swim.companionImage != nil && swim.partner == 0)
        for (i, friend) in swim.guideSwimmers.enumerated() {
          precondition(friend.sprite.width == BuddyWidth && friend.sprite.height == BuddyHeight)
          for b in swim.guideSwimmers.prefix(i) {
            maxOverlap = max(maxOverlap, sharedPixels(b, friend))
          }
        }
      }
      precondition(maxOverlap == 0, "Visible overlap during the turn: \(maxOverlap) pixels")
      // Immediately after a U-turn the tail points out of the desktop.
      for (x, facingRight) in [(76.0, true), (1972.0, false)] {
        swim.swimmingPose = Swimming(right: facingRight)
        let area = swim.displays[facingRight ? 0 : 1].safe
        for y in [54.0, 384.0, 724.0] {
          let edge = CGRect(x: x - 56, y: y - 30, width: 112, height: 60)
          swim.updateBuddy(edge, 34 + y, 0)
          precondition(
            swim.guideSwimmers.allSatisfy { area.contains($0.frame) },
            "friends at \(x), \(y): \(swim.guideSwimmers.map(\.frame))")
          precondition(area.contains(swim.companionBox), "second whale went offscreen")
        }
      }
      swim.swimmingPose = Swimming(right: true)
      let seam = CGRect(x: 1030, y: 290, width: 112, height: 60)
      swim.updateBuddy(seam, 32, 0)
      // The leader can cross first without pulling the pod into a line.
      precondition(swim.guideSwimmers.contains { $0.frame.minX < 1024 })
      precondition(swim.guideSwimmers.contains { $0.frame.minX > 1024 })
      precondition(
        swim.guideSwimmers.allSatisfy {
          hypot($0.frame.midX - seam.midX, $0.frame.midY - seam.midY) <= 89
        })
      swim.updateBuddy(box, 33, 0)
      let first = swim.guideSwimmers[0].sprite
      swim.updateBuddy(box, 33.001, 0)
      precondition(swim.guideSwimmers[0].sprite === first)

      // Draw a real layer tree without ordering the panel on the user's desktop.
      swim.lookState = swim.growthLook
      swim.kind = j.whale.species
      swim.paint(Breach(), leap: false, age: 30, time: 33, elapsed: 0, mouse: .zero, k: 1)
      swim.render(box, alpha: 1)
      let panel = swim.windows[0]!
      let surface = panel.contentView as! Surface
      precondition(!panel.isVisible && panel.ignoresMouseEvents && panel.sharingType == .readOnly)
      precondition(surface.friends.count == 7 && surface.follower.contents != nil)
      precondition(
        surface.friends.allSatisfy { $0.contents != nil && surface.bounds.contains($0.frame) })
      let raster = CGContext(
        data: nil, width: Int(surface.bounds.width) * 2, height: Int(surface.bounds.height) * 2,
        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      raster.scaleBy(x: 2, y: 2)
      surface.layer!.render(in: raster)
      let png = NSBitmapImageRep(cgImage: raster.makeImage()!)
      try! png.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "test-friends.png"))
      let edge = box.offsetBy(dx: 600, dy: 0)
      swim.updateBuddy(edge, 34, 0)
      swim.render(edge, alpha: 1)
      precondition(swim.windows[1] != nil && swim.windows[1]?.isVisible == false)
      let other = swim.windows[1]?.contentView as! Surface
      precondition(other.friends.count == 7)
      j.setAllCompanions(false)
      swim.updateBuddy(edge, 35, 0)
      swim.render(edge, alpha: 1)
      precondition(swim.guideSwimmers.isEmpty && surface.friends.isEmpty && other.friends.isEmpty)
      precondition(swim.companionImage != nil)
      swim.partner = -1
      swim.updateBuddy(edge, 36, 0)
      precondition(swim.companionImage == nil)
      print(
        "Visits at 3/10/20/40s, rest, focus, partner priority, group cards and display crossings passed.")
    }
  }
#endif
