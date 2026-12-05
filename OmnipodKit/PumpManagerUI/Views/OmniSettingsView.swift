//
//  OmniSettingsView.swift
//  OmnipodKit
//
//  From OmniBLE/PumpManageUI/Views/OmniBLESettingsView.swift
//  Created by Pete Schwamb on 3/8/20.
//  Copyright © 2020 Pete Schwamb. All rights reserved.
//

import SwiftUI
import LoopKit
import LoopKitUI
import RileyLinkBLEKit


struct OmniSettingsView: View  {
    
    @ObservedObject var viewModel: OmniSettingsViewModel

    @ObservedObject var rileyLinkListDataSource: RileyLinkListDataSource

    var handleRileyLinkSelection: (RileyLinkDevice) -> Void

    @State private var o5CertLoaded = false

    @State private var showingDeleteConfirmation = false

    @State private var showSuspendOptions = false

    @State private var showManualTempBasalOptions = false

    @State private var showSyncTimeOptions = false

    @State private var sendingTestBeepsCommand = false

    @State private var cancelingTempBasal = false

    /// Bumped after choosing a site so the site tile reads the new value.
    @State private var siteRevision = 0

    var supportedInsulinTypes: [InsulinType]

    @Environment(\.guidanceColors) var guidanceColors
    @Environment(\.insulinTintColor) var insulinTintColor
    @Environment(\.colorScheme) private var colorScheme

    private var isElara: Bool { OmniElara.isActive }

    private var daysRemaining: Int? {
        if case .timeRemaining(let remaining, _) = viewModel.lifeState, remaining > .days(1) {
            return Int(remaining.days)
        }
        return nil
    }

    private var hoursRemaining: Int? {
        if case .timeRemaining(let remaining, _) = viewModel.lifeState, remaining > .hours(1) {
            return Int(remaining.hours.truncatingRemainder(dividingBy: 24))
        }
        return nil
    }
    
    private var minutesRemaining: Int? {
        if case .timeRemaining(let remaining, _) = viewModel.lifeState, remaining < .hours(2) {
            return Int(remaining.minutes.truncatingRemainder(dividingBy: 60))
        }
        return nil
    }
    
    func timeComponent(value: Int, units: String) -> some View {
        Group {
            Text(String(value)).font(.system(size: 28)).fontWeight(.heavy)
                .foregroundColor(viewModel.podOk ? .primary : .secondary)
            Text(units).foregroundColor(.secondary)
        }
    }
    
    var lifecycleProgress: some View {
        VStack(spacing: 2) {
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                Text(self.viewModel.lifeState.localizedLabelText)
                    .foregroundColor(self.viewModel.lifeState.labelColor(using: guidanceColors))
                Spacer()
                daysRemaining.map { (days) in
                    timeComponent(value: days, units: days == 1 ?
                                  LocalizedString("day", comment: "Unit for singular day in pod life remaining") :
                                    LocalizedString("days", comment: "Unit for plural days in pod life remaining"))
                }
                hoursRemaining.map { (hours) in
                    timeComponent(value: hours, units: hours == 1 ?
                                  LocalizedString("hour", comment: "Unit for singular hour in pod life remaining") :
                                    LocalizedString("hours", comment: "Unit for plural hours in pod life remaining"))
                }
                minutesRemaining.map { (minutes) in
                    timeComponent(value: minutes, units: minutes == 1 ?
                                  LocalizedString("minute", comment: "Unit for singular minute in pod life remaining") :
                                    LocalizedString("minutes", comment: "Unit for plural minutes in pod life remaining"))
                }
            }
            .accessibilityElement(children: .combine)
            ProgressView(progress: CGFloat(self.viewModel.lifeState.progress)).accentColor(self.viewModel.lifeState.progressColor(guidanceColors: guidanceColors))
        }
    }
    
    func cancelDelete() {
        showingDeleteConfirmation = false
    }
    
    
    var deliverySectionTitle: String {
        if self.viewModel.isScheduledBasal {
            return LocalizedString("Scheduled Basal", comment: "Title of insulin delivery section")
        } else {
            return LocalizedString("Insulin Delivery", comment: "Title of insulin delivery section")
        }
    }
    
    var deliveryStatus: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(deliverySectionTitle)
                .foregroundColor(Color(UIColor.secondaryLabel))
            if viewModel.podOk, viewModel.isSuspendedOrResuming {
                HStack(alignment: .center) {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 34))
                        .fixedSize()
                        .foregroundColor(viewModel.suspendResumeButtonColor(guidanceColors: guidanceColors))
                        .accessibilityHidden(true)
                    FrameworkLocalText("Insulin\nSuspended", comment: "Text shown in insulin delivery space when insulin suspended")
                        .fontWeight(.bold)
                        .fixedSize()
                }
            } else if let basalRate = self.viewModel.basalDeliveryRate {
                HStack(alignment: .center) {
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        Text(self.viewModel.basalRateFormatter.string(from: basalRate) ?? "")
                            .font(.system(size: 28))
                            .fontWeight(.heavy)
                            .fixedSize()
                        FrameworkLocalText("U/hr", comment: "Units for showing temp basal rate").foregroundColor(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                HStack(alignment: .center) {
                    Image(systemName: "x.circle.fill")
                        .font(.system(size: 34))
                        .fixedSize()
                        .foregroundColor(guidanceColors.critical)
                        .accessibilityHidden(true)
                    FrameworkLocalText("No\nDelivery", comment: "Text shown in insulin remaining space when no pod is paired")
                        .fontWeight(.bold)
                        .fixedSize()
                }
            }
        }
    }

    func reservoir(filledPercent: CGFloat, fillColor: Color) -> some View {
        ZStack(alignment: Alignment(horizontal: .center, vertical: .center)) {
            GeometryReader { geometry in
                let offset = geometry.size.height * 0.05
                let fillHeight = geometry.size.height * 0.81
                Rectangle()
                    .fill(fillColor)
                    .mask(
                        Image(frameworkImage: "pod_reservoir_mask_swiftui")
                            .resizable()
                            .scaledToFit()
                    )
                    .mask(
                        Rectangle().path(in: CGRect(x: 0, y: offset + fillHeight - fillHeight * filledPercent, width: geometry.size.width, height: fillHeight * filledPercent))
                    )
            }
            Image(frameworkImage: "pod_reservoir_swiftui")
                .renderingMode(.template)
                .resizable()
                .foregroundColor(fillColor)
                .scaledToFit()
        }.frame(width: 23, height: 32)
    }

    var reservoirStatus: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(LocalizedString("Insulin Remaining", comment: "Header for insulin remaining on pod settings screen"))
                .foregroundColor(Color(UIColor.secondaryLabel))
            HStack {
                if let podError = viewModel.podError {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 34))
                        .fixedSize()
                        .foregroundColor(guidanceColors.critical)
                        .accessibilityHidden(true)

                    Text(podError).fontWeight(.bold)
                } else if let reservoirLevel = viewModel.reservoirLevel, let reservoirLevelHighlightState = viewModel.reservoirLevelHighlightState {
                    reservoir(filledPercent: CGFloat(reservoirLevel.percentage), fillColor: reservoirColor(for: reservoirLevelHighlightState))
                    Text(viewModel.reservoirText(for: reservoirLevel))
                        .font(.system(size: 28))
                        .fontWeight(.heavy)
                        .fixedSize()
                } else {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 34))
                        .fixedSize()
                        .foregroundColor(guidanceColors.warning)
                        .accessibilityHidden(true)
                    
                    FrameworkLocalText("No Pod", comment: "Text shown in insulin remaining space when no pod is paired").fontWeight(.bold)
                }
                
            }
        }
    }

    var manualTempBasalRow: some View {
        Button(action: {
            self.manualBasalTapped()
        }) {
            OmniElara.actionLabel(
                FrameworkLocalText("Set Temporary Basal Rate", comment: "Button title to set temporary basal rate"),
                systemImage: "gauge.with.dots.needle.33percent",
                color: .blue
            )
        }
        .sheet(isPresented: $showManualTempBasalOptions) {
            ManualTempBasalEntryView(
                enactBasal: { rate, duration, completion in
                    viewModel.runTemporaryBasalProgram(decisionId: nil, unitsPerHour: rate, for: duration) { error in
                        completion(error)
                        if error == nil {
                            showManualTempBasalOptions = false
                        }
                    }
                },
                didCancel: {
                    showManualTempBasalOptions = false
                },
                allowedRates: viewModel.allowedTempBasalRates
            )
        }
    }

    func suspendResumeRow() -> some View {
        HStack {
            Button(action: {
                self.suspendResumeTapped()
            }) {
                if isElara {
                    // Elara: the same rounded-square badge as the other actions
                    OmniElara.actionLabel(
                        Text(viewModel.suspendResumeActionText)
                            .foregroundColor(viewModel.suspendResumeActionColor()),
                        systemImage: viewModel.isSuspendedOrResuming ? "play.fill" : "pause.fill",
                        color: viewModel.suspendResumeButtonColor(guidanceColors: guidanceColors)
                    )
                } else {
                HStack {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(viewModel.suspendResumeButtonColor(guidanceColors: guidanceColors))
                    Text(viewModel.suspendResumeActionText)
                        .foregroundColor(viewModel.suspendResumeActionColor())
                }
                }
            }
            .actionSheet(isPresented: $showSuspendOptions) {
                suspendOptionsActionSheet
            }
            Spacer()
            if viewModel.basalTransitioning {
                ActivityIndicator(isAnimating: .constant(true), style: .medium)
            }
        }
    }

    private var doneButton: some View {
        Button(isElara
            ? LocalizedString("Close", comment: "Close button on the Elara pod settings screen")
            : LocalizedString("Done", comment: "Title of done button on OmniSettingsView"), action: {
            self.viewModel.doneTapped()
        })
    }

    var headerImage: some View {
        VStack(alignment: .center) {
            Image(frameworkImage: "Pod")
                .resizable()
                .aspectRatio(contentMode: ContentMode.fit)
                .frame(height: 100)
                .padding(.horizontal)
        }.frame(maxWidth: .infinity)
    }

    // MARK: - Elara

    /// "1 day 5 h" style time left, from the same parts as the classic view.
    private var elaraRemainingText: String? {
        var parts: [String] = []
        if let days = daysRemaining {
            parts.append("\(days) " + (days == 1 ? LocalizedString("day", comment: "Unit for singular day in pod life remaining") : LocalizedString("days", comment: "Unit for plural days in pod life remaining")))
        }
        if let hours = hoursRemaining {
            parts.append("\(hours) " + LocalizedString("h", comment: "Short unit for hours in pod life remaining"))
        }
        if let minutes = minutesRemaining {
            parts.append("\(minutes) " + LocalizedString("min", comment: "Short unit for minutes in pod life remaining"))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private var elaraShortDate: DateFormatter {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEMMMdjmm")
        return formatter
    }

    /// Elara version of the pod card: pod image, time left with its bar and dates, then tiles.
    private var elaraPodCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                Image(frameworkImage: "Pod")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 84, height: 70)
                    .opacity(viewModel.podOk ? 1 : 0.4)
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.lifeState.localizedLabelText)
                        .font(.subheadline)
                        .foregroundColor(viewModel.lifeState.labelColor(using: guidanceColors))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if let remaining = elaraRemainingText {
                        Text(remaining)
                            .font(.system(size: 22, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    ProgressView(progress: CGFloat(viewModel.lifeState.progress))
                        .accentColor(viewModel.lifeState.progressColor(guidanceColors: guidanceColors))
                    if let activatedAt = viewModel.activatedAt, let expiresAt = viewModel.expiresAt {
                        Text(elaraShortDate.string(from: activatedAt) + " – " + elaraShortDate.string(from: expiresAt))
                            .font(.caption)
                            .foregroundColor(OmniElara.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
                Spacer(minLength: 0)
            }
            .overlay(alignment: .topTrailing) {
                Button(action: {
                    sendingTestBeepsCommand = true
                    Task { @MainActor in
                        defer { sendingTestBeepsCommand = false }
                        try? await viewModel.playTestBeeps()
                    }
                }) {
                    Image(systemName: "speaker.wave.2.circle")
                        .imageScale(.large)
                        .foregroundColor(viewModel.hasConnection ? .accentColor : .secondary)
                }
                .buttonStyle(PlainButtonStyle())
                .accessibilityLabel(LocalizedString("Play Test Beeps", comment: "Accessibility label for the button that plays test beeps"))
                .disabled(sendingTestBeepsCommand)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                OmniElara.tile(deliverySectionTitle, scheme: colorScheme) { elaraDeliveryValue }
                OmniElara.tile(LocalizedString("Insulin Remaining", comment: "Header for insulin remaining on pod settings screen"), scheme: colorScheme) { elaraReservoirValue }
                OmniElara.tile(LocalizedString("Status", comment: "Elara pod card tile: pod status"), scheme: colorScheme) { elaraStatusValue }
                OmniElara.tile(LocalizedString("Warnings", comment: "Elara pod card tile: active pod notices"), scheme: colorScheme) {
                    Text(viewModel.notice?.title ?? LocalizedString("None", comment: "Elara pod card: no warnings"))
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundColor(viewModel.notice == nil ? .primary : guidanceColors.warning)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
            }

            // The lot as printed on the pod (e.g. PD1K01142651), with its sequence number
            if let podDetails = viewModel.podDetails {
                OmniElara.tile(LocalizedString("Lot Number", comment: "description label for lot number pod details row"), minHeight: 0, scheme: colorScheme) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "number")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color("LoopGreen"))
                        Text(podDetails.podType.isEros
                            ? String(format: "L%05u", podDetails.lotNumber)
                            : lotDecode(lot: podDetails.lotNumber).readableText)
                            .font(.system(size: 15, weight: .heavy))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .textSelection(.enabled)
                        Text(String(format: "%07d", podDetails.sequenceNumber))
                            .font(.caption)
                            .foregroundColor(OmniElara.muted)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
            }

            // Tap to choose another site; the app stores it in its site log
            let _ = siteRevision
            Menu {
                ForEach((UserDefaults.standard.array(forKey: "TrioElaraPodSites") as? [[String: String]]) ?? [], id: \.self) { site in
                    Button(site["label"] ?? "") {
                        UserDefaults.standard.set(site["label"], forKey: "TrioElaraPodSite")
                        UserDefaults.standard.set(viewModel.activatedAt ?? Date(), forKey: "TrioElaraPodSiteDate")
                        var info: [String: Any] = ["kind": "patch", "site": site["id"] ?? ""]
                        if let activatedAt = viewModel.activatedAt { info["activatedAt"] = activatedAt }
                        NotificationCenter.default.post(name: Notification.Name("TrioElaraSiteChosen"), object: nil, userInfo: info)
                        siteRevision += 1
                    }
                }
            } label: {
                OmniElara.tile(LocalizedString("Site", comment: "Elara pod card tile: where the pod was last placed"), minHeight: 0, scheme: colorScheme) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Image(systemName: "bandage")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color("LoopGreen"))
                        if let site = UserDefaults.standard.string(forKey: "TrioElaraPodSite") {
                            Text(site)
                                .font(.system(size: 15, weight: .heavy))
                                .lineLimit(1)
                            if let placedAt = UserDefaults.standard.object(forKey: "TrioElaraPodSiteDate") as? Date {
                                Text(elaraShortDate.string(from: placedAt))
                                    .font(.caption)
                                    .foregroundColor(OmniElara.muted)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        } else {
                            Text("–").font(.system(size: 15, weight: .heavy))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private var elaraDeliveryValue: some View {
        if viewModel.podOk, viewModel.isSuspendedOrResuming {
            Text(LocalizedString("Insulin Suspended", comment: "Elara pod card: delivery suspended"))
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(viewModel.suspendResumeButtonColor(guidanceColors: guidanceColors))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        } else if let basalRate = viewModel.basalDeliveryRate {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(viewModel.basalRateFormatter.string(from: basalRate) ?? "")
                    .font(.system(size: 20, weight: .heavy))
                FrameworkLocalText("U/hr", comment: "Units for showing temp basal rate")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(OmniElara.muted)
            }
        } else {
            FrameworkLocalText("No Delivery", comment: "Label for No Delivery row")
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(guidanceColors.critical)
        }
    }

    @ViewBuilder private var elaraReservoirValue: some View {
        if let podError = viewModel.podError {
            Text(podError)
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(guidanceColors.critical)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        } else if let reservoirLevel = viewModel.reservoirLevel, let state = viewModel.reservoirLevelHighlightState {
            HStack(spacing: 6) {
                reservoir(filledPercent: CGFloat(reservoirLevel.percentage), fillColor: reservoirColor(for: state))
                    .scaleEffect(0.7)
                    .frame(width: 16, height: 22)
                Text(viewModel.reservoirText(for: reservoirLevel))
                    .font(.system(size: 20, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        } else {
            FrameworkLocalText("No Pod", comment: "Text shown in insulin remaining space when no pod is paired")
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(guidanceColors.warning)
        }
    }

    @ViewBuilder private var elaraStatusValue: some View {
        if viewModel.podError != nil {
            Text(LocalizedString("Error", comment: "Elara pod card: pod status with an error"))
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(guidanceColors.critical)
        } else if viewModel.noPod {
            FrameworkLocalText("No Pod", comment: "Text shown in insulin remaining space when no pod is paired")
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(guidanceColors.warning)
        } else {
            Text(LocalizedString("Active", comment: "Elara pod card: pod status when working"))
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(Color("LoopGreen"))
        }
    }

    var body: some View {
        List {
            Group {
                Group {
                Section() {
                    if isElara {
                        elaraPodCard
                        if let faultAction = viewModel.recoveryText {
                            Text(faultAction)
                                .font(Font.footnote.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                    VStack(alignment: .trailing) {
                        Button(action: {
                            sendingTestBeepsCommand = true
                            Task { @MainActor in
                                defer {
                                    // Executed after playTestBeeps() returns or throws
                                    sendingTestBeepsCommand = false
                                }
                                try? await viewModel.playTestBeeps()
                                // No errors are displayed when using the sound icon to play test beeps.
                                // Pod Diagnostics->Play Test Beeps will play beeps & display any errors.
                            }
                        }) {
                            Image(systemName: "speaker.wave.2.circle")
                                .imageScale(.large)
                                .foregroundColor(viewModel.hasConnection ? .accentColor : .secondary)
                                .padding(.top,5)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .accessibilityLabel(LocalizedString("Play Test Beeps", comment: "Accessibility label for the button that plays test beeps"))
                        // Not gated on hasConnection. That var means different things by pod type — the
                        // pod link for BLE pods, whether ANY RileyLink is connected (independent of pod
                        // availability) for Eros; see OmniPumpManager.hasConnection. In neither case does
                        // "not connected right now" mean the command can't run: playTestBeeps goes through
                        // the normal command path, which acquires the link itself. The icon still greys out
                        // to show there is no live link, but the button stays tappable, so a beep can be
                        // used to check whether the pod is actually reachable. Every other action on this
                        // screen gates on podOk rather than on connectivity.
                        .disabled(sendingTestBeepsCommand)

                        headerImage

                        lifecycleProgress
                    
                        HStack(alignment: .top) {
                            deliveryStatus
                            Spacer()
                            reservoirStatus
                        }
                        if let faultAction = viewModel.recoveryText {
                            Divider()
                            Text(faultAction)
                                .font(Font.footnote.weight(.semibold))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    }
                    if let notice = viewModel.notice {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(notice.title)
                                .font(Font.subheadline.weight(.bold))
                            Text(notice.description)
                                .font(Font.footnote.weight(.semibold))
                        }.padding(.vertical, 8)
                    }
                }

                // Persistent advisory for InPlay-variant pods on affected iPhone models (iPhone 16
                // family / iPhone 17e): connection establishment can stall and is retried
                // automatically, so slower-than-normal connects are expected. Tap for details.
                if viewModel.connectionSlownessExpected {
                    Section {
                        NavigationLink(destination: InPlayConnectionInfoView()) {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(LocalizedString("Slower Connections Expected", comment: "Title of InPlay connection notice row"))
                                        .font(Font.subheadline.weight(.semibold))
                                    Text(LocalizedString("This pod and phone combination can be slow to connect.", comment: "Subtitle of InPlay connection notice row"))
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }

                // Advisory: a host requested pump-provided background heartbeats. On these combos the
                // normal (StartDelay) heartbeat probe can't be used, so wakes come from link drops
                // instead — workable, but less regular than on unaffected pods.
                if viewModel.bleHeartbeatDegraded {
                    Section {
                        NavigationLink(destination: InPlayConnectionInfoView()) {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(.orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(LocalizedString("Reduced Background Wake-Ups", comment: "Title of BLE heartbeat degraded notice row"))
                                        .font(Font.subheadline.weight(.semibold))
                                    Text(LocalizedString("Background wake-ups from the pod are less frequent on this pod and phone combination.", comment: "Subtitle of BLE heartbeat degraded notice row"))
                                        .font(.footnote)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    }
                }

                let lifeState = self.viewModel.lifeState
                let nextAction = lifeState.nextPodLifecycleAction
                Section(header: SectionHeader(label: LocalizedString("Actions", comment: "Section header for Actions section"))) {
                    // If need to pair a pod or finish its setup, display this as the only available action
                    if nextAction == .pairAndPrime || nextAction == .confirmAttachment || nextAction == .insertCannula {
                        Section() {
                            Button(action: {
                                if self.viewModel.podType == unknownOmnipodType {
                                    self.viewModel.navigateTo?(.selectPodType)
                                } else if self.viewModel.podType.isO5 &&
                                    !O5CertificateStore.contains(self.viewModel.controllerId)
                                {
                                    if O5CertificateStore.isEmpty {
                                        // No longer have any O5 Certificates,
                                        // navigate to O5 Setup to download one.
                                        self.viewModel.navigateTo?(.o5KeySetup)
                                    } else {
                                        // Simply refresh to pick up another certificate
                                        self.viewModel.refreshO5IdsFromCertStore()
                                    }
                                } else {
                                    // Either .pairAndPrime, .confirmAttachment or .insertCannula
                                    self.viewModel.navigateTo?(nextAction)
                                }
                            }) {
                                // Either "Pair Pod" or "Finish Setup"
                                Text(lifeState.nextPodLifecycleActionDescription)
                                    .foregroundColor(lifeState.nextPodLifecycleActionColor)
                            }
                        }
                    } else {
                        suspendResumeRow()
                            .disabled(!self.viewModel.podOk)
                        if self.viewModel.podOk, case .suspended(let suspendDate) = self.viewModel.basalDeliveryState {
                            HStack {
                                FrameworkLocalText("Suspended At", comment: "Label for suspended at time")
                                Spacer()
                                Text(self.viewModel.timeFormatter.string(from: suspendDate))
                                    .foregroundColor(Color.secondary)
                            }
                        }
                    }
                }
                .elaraTightSection(isElara)

                if lifeState.nextPodLifecycleAction == .deactivate {
                    Section() {
                        if let manualTempRemaining = self.viewModel.manualBasalTimeRemaining, let remainingText = self.viewModel.timeRemainingFormatter.string(from: manualTempRemaining) {
                            HStack {
                                if cancelingTempBasal {
                                    ProgressView()
                                        .padding(.trailing)
                                } else {
                                    Image(systemName: "exclamationmark.circle.fill")
                                        .font(.system(size: 22))
                                        .foregroundColor(guidanceColors.warning)
                                        .accessibilityHidden(true)
                                }
                                Button(action: {
                                    self.cancelManualBasal()
                                }) {
                                    FrameworkLocalText("Cancel Manual Basal", comment: "Button title to cancel manual basal")
                                }
                            }
                            HStack {
                                FrameworkLocalText("Remaining", comment: "Label for remaining time of manual basal")
                                Spacer()
                                Text(remainingText)
                                    .foregroundColor(.secondary)
                            }
                        } else {
                            manualTempBasalRow
                        }
                    }
                    .disabled(cancelingTempBasal || !self.viewModel.podOk)
                    .elaraTightSection(isElara)

                    Section() {
                        Button(action: {
                            self.viewModel.navigateTo?(.deactivate)
                        }) {
                            OmniElara.actionLabel(
                                Text(lifeState.nextPodLifecycleActionDescription)
                                    .foregroundColor(lifeState.nextPodLifecycleActionColor),
                                systemImage: "xmark",
                                color: lifeState.nextPodLifecycleActionColor
                            )
                        }
                    }
                    .elaraTightSection(isElara)
                }

                if self.viewModel.podType.isEros {
                    Section(header: HStack {
                        FrameworkLocalText("Devices", comment: "Header for devices section of OmniSettingsView")
                        Spacer()
                        ProgressView()
                    }) {
                        ForEach(rileyLinkListDataSource.devices, id: \.peripheralIdentifier) { device in
                            Toggle(isOn: rileyLinkListDataSource.autoconnectBinding(for: device)) {
                                HStack {
                                    Text(device.name ?? "Unknown")
                                    Spacer()
                                    if rileyLinkListDataSource.autoconnectBinding(for: device).wrappedValue {
                                        if device.isConnected {
                                            Text(formatRSSI(rssi:device.rssi)).foregroundColor(.secondary)
                                        } else {
                                            Image(systemName: "wifi.exclamationmark")
                                                .imageScale(.large)
                                                .foregroundColor(guidanceColors.warning)
                                        }
                                    }
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    handleRileyLinkSelection(device)
                                }
                            }
                        }
                    }
                }

                Section() {
                    HStack {
                        FrameworkLocalText("Activation", comment: "Label for Activation row")
                        Spacer()
                        Text(self.viewModel.activatedAtString)
                            .foregroundColor(Color.primary)
                    }

                    HStack {
                        FrameworkLocalText("Expiration", comment: "Label for Expiration row")
                        Spacer()
                        Text(self.viewModel.expiresAtString)
                            .foregroundColor(Color.primary)
                    }

                    HStack {
                        if viewModel.podDetails?.fault != nil {
                            FrameworkLocalText("Faulted", comment: "Label for Faulted row")
                            Spacer()
                            Text(self.viewModel.deliveryStoppedAtString)
                                .foregroundColor(Color.primary)
                        } else {
                            FrameworkLocalText("No Delivery", comment: "Label for No Delivery row")
                            Spacer()
                            Text(self.viewModel.noDeliveryAtString)
                                .foregroundColor(Color.primary)
                        }
                    }

                    let localizedPodDetailsStr = LocalizedString("Pod Details", comment: "Text for Pod Details row and page")
                    if let podDetails = self.viewModel.podDetails {
                        NavigationLink(destination: PodDetailsView(podDetails: podDetails,
                                                                   title: localizedPodDetailsStr))
                        {
                            Text(localizedPodDetailsStr)
                                .foregroundColor(Color.primary)
                        }
                    } else {
                        HStack {
                            Text(localizedPodDetailsStr)
                            Spacer()
                            FrameworkLocalText("—", comment: "Omnipod UI text")
                                .foregroundColor(Color.secondary)
                        }
                    }

                    let localizedPreviousPodDetailsStr = LocalizedString("Previous Pod", comment: "Text for Previous Pod row and page")
                    if let previousPodDetails = viewModel.previousPodDetails {
                        NavigationLink(destination: PodDetailsView(podDetails: previousPodDetails,
                                                                   title: localizedPreviousPodDetailsStr))
                        {
                            Text(localizedPreviousPodDetailsStr)
                                .foregroundColor(Color.primary)
                        }
                    } else {
                        HStack {
                            Text(localizedPreviousPodDetailsStr)
                            Spacer()
                            FrameworkLocalText("—", comment: "Omnipod UI text")
                                .foregroundColor(Color.secondary)
                        }
                    }
                }

                Section(header: SectionHeader(label: LocalizedString("Configuration", comment: "Section header for configuration section")))
                {
                    let reservoirLevel = viewModel.reservoirLevel?.rawValue ?? Pod.reservoirCapacity + Pod.pulseSize
                    NavigationLink(destination:
                                    NotificationSettingsView(
                                        dateFormatter: self.viewModel.dateFormatter,
                                        expirationReminderDefault: self.$viewModel.expirationReminderDefault,
                                        scheduledReminderDate: self.viewModel.expirationReminderDate,
                                        allowedScheduledReminderDates: self.viewModel.allowedScheduledReminderDates,
                                        lowReservoirReminderDefaultValue: self.viewModel.defaultLowReservoirAlertValue,
                                        lowReservoirReminderValue: self.viewModel.lowReservoirAlertValue,
                                        reservoirLevel: reservoirLevel,
                                        hasActivePod: !viewModel.noPod,
                                        onSaveScheduledExpirationReminder: self.viewModel.saveScheduledExpirationReminder,
                                        onSaveLowReservoir: self.viewModel.saveLowReservoirReminder,
                                        onSaveLowReservoirDefault: self.viewModel.saveDefaultLowReservoirReminder)
                                   )
                    {
                        FrameworkLocalText("Notification Settings", comment: "Text for Notification Settings disclosure row")
                            .foregroundColor(Color.primary)
                    }

                    NavigationLink(destination: BeepPreferenceSelectionView(initialValue: viewModel.beepPreference, onSave: viewModel.setConfirmationBeeps)) {
                        HStack {
                            FrameworkLocalText("Confidence Reminders", comment: "Text for confidence reminders navigation link")
                                .foregroundColor(Color.primary)
                            Spacer()
                            Text(viewModel.beepPreference.title)
                                .foregroundColor(.secondary)
                        }
                    }

                    NavigationLink(destination: SilencePodSelectionView(initialValue: viewModel.silencePodPreference,
                                                                        initialSilenceTimeEndTime: viewModel.silencePodEnd,
                                                                        onSave: viewModel.setSilencePod,
                                                                        noSilentBeep: viewModel.noSilentBeep))
                    {
                        HStack {
                            /// If we have a silence pod end time, use an alternate row title and display this time.
                            /// This time may be in the past if the pump manager hasn't yet disabled silence mode
                            /// which will then callback to reset the silencePod & silencePodEnd ViewModel variables.
                            if let endTime = viewModel.silencePodEnd {
                                FrameworkLocalText("Silence Pod Ends", comment: "Text for Silence Pod Ends navigation link")
                                    .foregroundColor(Color.primary)
                                Spacer()
                                Text(viewModel.timeFormatter.string(from: endTime))
                                    .foregroundColor(.secondary)
                            } else {
                                FrameworkLocalText("Silence Pod", comment: "Text for Silence Pod navigation link")
                                    .foregroundColor(Color.primary)
                                Spacer()
                                Text(viewModel.silencePodPreference.title)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }

                    NavigationLink(destination: InsulinTypeSetting(initialValue: viewModel.insulinType, supportedInsulinTypes: supportedInsulinTypes, allowUnsetInsulinType: false, didChange: viewModel.didChangeInsulinType)) {
                        HStack {
                            FrameworkLocalText("Insulin Type", comment: "Text for insulin type navigation link")
                                .foregroundColor(Color.primary)
                            if let currentTitle = viewModel.insulinType?.brandName {
                                Spacer()
                                Text(currentTitle)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                }

                Section() {
                    HStack {
                        FrameworkLocalText("Pump Time", comment: "The title of the command to change pump time zone")
                        Spacer()
                        if viewModel.isClockOffset {
                            Image(systemName: "clock.fill")
                                .foregroundColor(guidanceColors.warning)
                        }
                        TimeView(timeZone: viewModel.timeZone)
                            .foregroundColor( viewModel.isClockOffset ? guidanceColors.warning : nil)
                    }
                    if viewModel.synchronizingTime {
                        HStack {
                            FrameworkLocalText("Adjusting Pump Time...", comment: "Text indicating ongoing pump time synchronization")
                                .foregroundColor(.secondary)
                            Spacer()
                            ActivityIndicator(isAnimating: .constant(true), style: .medium)
                        }
                    } else if self.viewModel.timeZone != TimeZone.currentFixed {
                        Button(action: {
                            showSyncTimeOptions = true
                        }) {
                            FrameworkLocalText("Sync to Current Time", comment: "The title of the command to change pump time zone")
                        }
                        .actionSheet(isPresented: $showSyncTimeOptions) {
                            syncPumpTimeActionSheet
                        }
                    }
                }

                Section() {
                    let localizedPodDiagnosticsStr = LocalizedString("Pod Diagnostics", comment: "Title for the Pod Diagnostic row and page")
                    NavigationLink(destination: PodDiagnosticsView(
                        title: localizedPodDiagnosticsStr,
                        diagnosticCommands: viewModel.diagnosticCommands,
                        hasPairedNonFaultedPod: viewModel.hasPairedNonFaultedPod,
                        noPod: viewModel.noPod))
                    {
                        Text(localizedPodDiagnosticsStr)
                            .foregroundColor(Color.primary)
                    }
                    if !self.viewModel.podType.isEros {
                        let localizedPodKeepAliveStr = LocalizedString("Pod Keep Alive",
                            comment: "Title for the pod keep alive row and page")
                        NavigationLink(destination: PodKeepAliveView(title: localizedPodKeepAliveStr,
                            initialValue: viewModel.podKeepAlivePreference,
                            onChange: viewModel.setPodKeepAlive))
                        {
                            HStack {
                                Text(localizedPodKeepAliveStr)
                                    .foregroundColor(Color.primary)
                                Spacer()
                                Text(viewModel.podKeepAlivePreference.displayTitle)
                                    .foregroundColor(Color.secondary)
                            }
                        }

                        if viewModel.podKeepAlivePreference == .rileyLink {
                            ForEach(rileyLinkListDataSource.devices, id: \.peripheralIdentifier) { device in
                                Toggle(isOn: rileyLinkListDataSource.autoconnectBinding(for: device)) {
                                    HStack {
                                        Text(device.name ?? "Unknown")
                                        Spacer()
                                        if rileyLinkListDataSource.autoconnectBinding(for: device).wrappedValue {
                                            if device.isConnected {
                                                Text(formatRSSI(rssi: device.rssi))
                                                    .foregroundColor(.secondary)
                                            } else {
                                                Image(systemName: "wifi.exclamationmark")
                                                    .imageScale(.large)
                                                    .foregroundColor(guidanceColors.warning)
                                            }
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        handleRileyLinkSelection(device)
                                    }
                                }
                            }
                        }
                    }
                }

                Section() {
                    NavigationLink(destination: Omnipod5SupportView(
                        podType: viewModel.podType,
                        controllerId: viewModel.controllerId,
                        hasActivePod: !viewModel.noPod,
                        refreshO5IdsFromCertStore: viewModel.refreshO5IdsFromCertStore,
                        onCertStoreChanged: { o5CertLoaded = !O5RegistrationData.isEmpty }))
                    {
                        HStack(spacing: 12) {
                            Image(systemName: o5CertLoaded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundColor(o5CertLoaded ? .green : guidanceColors.warning)
                            FrameworkLocalText("Omnipod 5 Support", comment: "Text for Omnipod 5 Support navigation link in OmniSettingsView")
                                .foregroundColor(Color.primary)
                        }
                    }
                }


                if self.viewModel.lifeState.allowsPumpManagerRemoval {
                    Section() {
                        Button(action: {
                            self.showingDeleteConfirmation = true
                        }, label: {
                            HStack {
                                Spacer()
                                FrameworkLocalText("Switch to another pod or pump type", comment: "Label for the switch to another pod or pump type button")
                                    .foregroundColor(guidanceColors.critical)
                                Spacer()
                            }
                        })
                        .actionSheet(isPresented: $showingDeleteConfirmation) {
                            switchInsulinDeliveryDeviceActionSheet
                        }
                    }
                }
                }
                .listRowBackground(isElara ? OmniElara.cardFill(colorScheme) : nil)
            }
            .elaraRows()
        }
        .elaraListBackground()
        .scrollContentBackground(isElara ? .hidden : .automatic)
        .background(isElara ? AnyView(OmniElara.background(colorScheme).ignoresSafeArea()) : AnyView(EmptyView()))
        .onAppear {
            rileyLinkListDataSource.isScanningEnabled = (viewModel.podType.isEros || viewModel.podKeepAlivePreference == .rileyLink)
        }
        .onDisappear {
            rileyLinkListDataSource.isScanningEnabled = false
        }
        .onChange(of: viewModel.podKeepAlivePreference) { oldValue, newValue in
            rileyLinkListDataSource.isScanningEnabled = (newValue == .rileyLink)
        }
        .alert(isPresented: $viewModel.alertIsPresented, content: { alert(for: viewModel.activeAlert!) })
        .insetGroupedListStyle()
        .navigationBarItems(trailing: doneButton)
        .navigationBarTitle(self.viewModel.viewTitle)
        .task {
            // Ensure both built-in (dlsym) and Keychain-persisted certs are restored
            // before reading the registry, then seed the status badge.
            _ = O5CertificateStore.isEmpty
            o5CertLoaded = !O5RegistrationData.isEmpty
        }
    }

    var syncPumpTimeActionSheet: ActionSheet {
        ActionSheet(title: FrameworkLocalText("Time Change Detected", comment: "Title for pod sync time action sheet."), message: FrameworkLocalText("The time on your pump is different from the current time. Do you want to update the time on your pump to the current time?", comment: "Message for pod sync time action sheet"), buttons: [
            .default(FrameworkLocalText("Yes, Sync to Current Time", comment: "Button text to confirm pump time sync")) {
                self.viewModel.changeTimeZoneTapped()
            },
            .cancel(FrameworkLocalText("No, Keep Pump As Is", comment: "Button text to cancel pump time sync"))
        ])
    }

    var switchInsulinDeliveryDeviceActionSheet: ActionSheet {
        let promptMessage = String(format: LocalizedString(
            "Please select if you'd like to switch from using %1@ pods to another pod type or to some other pump type.",
            comment: "Message for switch insulin device action sheet (1: pod type)"),
            self.viewModel.podType.description
        )
        return ActionSheet(
            title: FrameworkLocalText("Switch Insulin Delivery Device",
                comment: "Title for switch insulin delivery device action sheet."),
            message: Text(promptMessage),
            buttons: [
                .destructive(FrameworkLocalText("Switch pod type",
                    comment: "Button text to confirm switching pod type")) {
                    self.viewModel.stopUsingPodTypeTapped()
                },
                .destructive(FrameworkLocalText("Switch pump type",
                    comment: "Button text to confirm switching pump type")) {
                    self.viewModel.stopUsingPumpTypeTapped()
                },
                .cancel()
            ]
        )
    }

    var suspendOptionsActionSheet: ActionSheet {
        ActionSheet(
            title: FrameworkLocalText("Suspend Delivery", comment: "Title for suspend duration selection action sheet"),
            message: FrameworkLocalText("Insulin delivery will be stopped until you resume manually. Select when you want to be reminded to resume delivery?", comment: "Message for suspend duration selection action sheet"),
            buttons: [
                .default(FrameworkLocalText("30 minutes", comment: "Button text for 30 minute suspend duration"), action: { self.viewModel.suspendDelivery(duration: .minutes(30)) }),
                .default(FrameworkLocalText("1 hour", comment: "Button text for 1 hour suspend duration"), action: { self.viewModel.suspendDelivery(duration: .hours(1)) }),
                .default(FrameworkLocalText("1 hour 30 minutes", comment: "Button text for 1 hour 30 minute suspend duration"), action: { self.viewModel.suspendDelivery(duration: .hours(1.5)) }),
                .default(FrameworkLocalText("2 hours", comment: "Button text for 2 hour suspend duration"), action: { self.viewModel.suspendDelivery(duration: .hours(2)) }),
                .cancel()
            ])
    }

    func suspendResumeTapped() {
        switch self.viewModel.basalDeliveryState {
        case .active, .tempBasal:
            showSuspendOptions = true
        case .suspended:
            self.viewModel.resumeDelivery()
        default:
            break
        }
    }

    func manualBasalTapped() {
        showManualTempBasalOptions = true
    }

    func cancelManualBasal() {
        cancelingTempBasal = true
        viewModel.runTemporaryBasalProgram(decisionId: nil, unitsPerHour: 0, for: 0) { error in
            cancelingTempBasal = false
            if let error = error {
                self.viewModel.activeAlert = .cancelManualBasalError(error)
            }
        }
    }

    
    func errorText(_ error: Error) -> String {
        if let error = error as? LocalizedError {
            return [error.localizedDescription, error.recoverySuggestion].compactMap{$0}.joined(separator: ". ")
        } else {
            return error.localizedDescription
        }
    }
    
    func alert(for alert: OmniSettingsViewAlert) -> SwiftUI.Alert {
        switch alert {
        case .suspendError(let error):
            return SwiftUI.Alert(
                title: FrameworkLocalText("Failed to Suspend Insulin Delivery", comment: "Alert title for suspend error"),
                message: Text(errorText(error))
            )
            
        case .resumeError(let error):
            return SwiftUI.Alert(
                title: FrameworkLocalText("Failed to Resume Insulin Delivery", comment: "Alert title for resume error"),
                message: Text(errorText(error))
            )
            
        case .syncTimeError(let error):
            return SwiftUI.Alert(
                title: FrameworkLocalText("Failed to Set Pump Time", comment: "Alert title for time sync error"),
                message: Text(errorText(error))
            )

        case .cancelManualBasalError(let error):
            return SwiftUI.Alert(
                title: FrameworkLocalText("Failed to Cancel Manual Basal", comment: "Alert title for failing to cancel manual basal error"),
                message: Text(errorText(error))
            )

        }
    }

    func reservoirColor(for reservoirLevelHighlightState: ReservoirLevelHighlightState) -> Color {
        switch reservoirLevelHighlightState {
        case .normal:
            return insulinTintColor
        case .warning:
            return guidanceColors.warning
        case .critical:
            return guidanceColors.critical
        }
    }

    var decimalFormatter: NumberFormatter = {
        let formatter = NumberFormatter()

        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2

        return formatter
    }()

    private func formatRSSI(rssi: Int?) -> String {
        if let rssi = rssi, let rssiStr = decimalFormatter.decibleString(from: rssi) {
            return rssiStr
        } else {
            return ""
        }
    }

}


extension View {
    /// Elara: action sections sit close together (8 pt) instead of the list's default gap.
    @ViewBuilder func elaraTightSection(_ active: Bool) -> some View {
        if active {
            listSectionSpacing(8)
        } else {
            self
        }
    }
}

/// Shared Elara styling for the Omnipod screens. Trio sets "TrioElaraSkinActive" when the skin is on.
enum OmniElara {
    static var isActive: Bool { UserDefaults.standard.bool(forKey: "TrioElaraSkinActive") }

    static let muted = Color(red: 143 / 255, green: 148 / 255, blue: 156 / 255)

    static func cardFill(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.05) : Color.white.opacity(0.72)
    }

    static func background(_ scheme: ColorScheme) -> LinearGradient {
        scheme == .dark
            ? LinearGradient(colors: [Color(red: 0.08, green: 0.15, blue: 0.35), Color(red: 0.05, green: 0.09, blue: 0.19), Color(red: 0.04, green: 0.06, blue: 0.11)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color(red: 0.86, green: 0.92, blue: 0.81), Color(red: 0.96, green: 0.97, blue: 0.94)], startPoint: .top, endPoint: .bottom)
    }

    /// A small heading over a value on a soft tile, like the G7 screen.
    static func tile<Content: View>(
        _ label: String,
        minHeight: CGFloat = 46,
        scheme: ColorScheme,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .heavy))
                .kerning(0.6)
                .foregroundColor(muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            content()
        }
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(scheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.03))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06), lineWidth: 1)
        )
    }

    /// An explanation with a round tinted icon in front (only in Elara).
    @ViewBuilder static func infoLabel<Label: View>(_ label: Label, systemImage: String) -> some View {
        if isActive {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color("LoopGreen"))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color("LoopGreen").opacity(0.14)))
                label
            }
        } else {
            label
        }
    }

    /// A row title with a tinted SF Symbol badge in front (only in Elara).
    @ViewBuilder static func actionLabel<Label: View>(_ label: Label, systemImage: String, color: Color) -> some View {
        if isActive {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(color)
                    .frame(width: 26, height: 26)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color.opacity(0.14)))
                label
            }
        } else {
            label
        }
    }
}
