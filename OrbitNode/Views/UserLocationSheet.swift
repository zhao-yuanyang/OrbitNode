import SwiftUI
import UIKit

struct UserLocationSheet: View {
    @ObservedObject var viewModel: OrbitViewModel
    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.dismiss) private var dismiss

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .none
        f.timeStyle = .medium
        return f
    }()

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    headerSection
                    modeSwitcherSection
                    if let error = viewModel.userLocationError {
                        errorSection(error)
                    }
                    if let snapshot = viewModel.userLocation {
                        detailsSection(snapshot)
                        if let nearest = snapshot.nearestServer(in: viewModel.servers) {
                            nearestServerSection(server: nearest.server, distanceKm: nearest.distanceKm)
                        }
                    }
                    if viewModel.userLocationMode != .off {
                        Button(role: .destructive) {
                            HapticService.impact(.light)
                            viewModel.setUserLocationMode(.off)
                            dismiss()
                        } label: {
                            Label(L10n.tr("location.hide_action"), systemImage: "location.slash")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 46)
                        }
                        .tint(OrbitStyle.muted)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 22)
                .padding(.bottom, 28)
            }

            if let toast = viewModel.toastItem {
                ToastBannerView(item: toast)
                    .padding(.top, 12)
                    .padding(.horizontal, 20)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(10)
            }
        }
        .background(OrbitStyle.ink.opacity(0.92).ignoresSafeArea())
        .environment(\.locale, languageManager.effectiveLocale)
        .preferredColorScheme(.dark)
    }

    private var headerSection: some View {
        HStack(spacing: 12) {
            Image(systemName: viewModel.userLocation?.source.symbolName ?? "location.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(UserLocationAnnotationView.beaconBlue)
                .frame(width: 48, height: 48)
                .background(
                    UserLocationAnnotationView.beaconBlue.opacity(0.16),
                    in: RoundedRectangle(cornerRadius: 15, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(viewModel.userLocation?.localizedRegionName ?? L10n.tr("location.pin_title"))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    Text(viewModel.userLocation?.source.badgeText ?? viewModel.userLocationMode.displayName)
                        .foregroundStyle(UserLocationAnnotationView.beaconBlue)
                    if let snapshot = viewModel.userLocation {
                        Text(verbatim: "·")
                            .foregroundStyle(OrbitStyle.muted)
                        Text(L10n.tr("billing.updated_at", Self.timeFormatter.string(from: snapshot.updatedAt)))
                            .foregroundStyle(OrbitStyle.muted)
                    }
                }
                .font(.footnote.monospacedDigit().weight(.medium))
            }

            Spacer(minLength: 0)
            OrbitIconButton(icon: "xmark", label: L10n.tr("common.close")) { dismiss() }
        }
    }

    private var modeSwitcherSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                sourceButton(.deviceGPS)
                sourceButton(.localIP)
            }

            if viewModel.userLocationMode != .off {
                Button {
                    HapticService.impact(.light)
                    Task { await viewModel.refreshUserLocation(focusOnGlobe: true) }
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.isLocatingUser {
                            ProgressView().controlSize(.small).tint(OrbitStyle.ink)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text(L10n.tr(viewModel.isLocatingUser ? "location.locating" : "location.refresh_btn"))
                    }
                }
                .buttonStyle(OrbitButtonStyle())
                .disabled(viewModel.isLocatingUser)
            }
        }
    }

    private func sourceButton(_ mode: UserLocationMode) -> some View {
        let selected = viewModel.userLocationMode == mode
        return Button {
            HapticService.selection()
            viewModel.setUserLocationMode(mode, focusOnGlobe: true)
        } label: {
            Label(mode.displayName, systemImage: mode.symbolName)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(selected ? OrbitStyle.ink : .white)
                .background(
                    selected ? UserLocationAnnotationView.beaconBlue : OrbitStyle.panel,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(selected ? Color.clear : OrbitStyle.line)
                )
        }
        .buttonStyle(.plain)
    }

    private func errorSection(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote)
                .foregroundStyle(OrbitStyle.warning)
                .lineSpacing(3)

            if viewModel.isUserLocationPermissionDenied {
                HStack(spacing: 10) {
                    Button(L10n.tr("location.switch_to_ip")) {
                        HapticService.selection()
                        viewModel.setUserLocationMode(.localIP, focusOnGlobe: true)
                    }
                    .buttonStyle(OrbitButtonStyle(primary: false, compact: true))

                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        Button(L10n.tr("location.open_settings")) {
                            UIApplication.shared.open(settingsURL)
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(OrbitStyle.muted)
                    }
                }
            }
        }
        .orbitPanel()
    }

    private func detailsSection(_ snapshot: UserLocationSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            OrbitHeading(title: L10n.tr("location.details_title"), icon: "mappin.and.ellipse")

            infoRow(label: L10n.tr("location.coordinates"), value: snapshot.formattedCoordinate)

            if let ip = snapshot.ipAddress, !ip.isEmpty {
                Divider().overlay(OrbitStyle.line)
                Button {
                    UIPasteboard.general.string = ip
                    HapticService.notification(.success)
                    viewModel.showToast(L10n.tr("toast.copied_ip", ip), icon: "doc.on.doc.fill", tint: .accentColor)
                } label: {
                    HStack {
                        Text(L10n.tr("location.public_ip"))
                            .font(.subheadline)
                            .foregroundStyle(OrbitStyle.muted)
                        Spacer()
                        Text(ip)
                            .font(.system(.subheadline, design: .monospaced, weight: .semibold))
                            .foregroundStyle(.white)
                        Image(systemName: "doc.on.doc")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .buttonStyle(.plain)
            }

            if let isp = snapshot.isp, !isp.isEmpty {
                Divider().overlay(OrbitStyle.line)
                infoRow(label: L10n.tr("location.network_isp"), value: isp)
            }

            if let accuracy = snapshot.accuracyMeters {
                Divider().overlay(OrbitStyle.line)
                let formattedAccuracy = accuracy >= 1000
                    ? String(format: "±%.1f km", accuracy / 1000)
                    : String(format: "±%d m", Int(accuracy.rounded()))
                infoRow(label: L10n.tr("location.accuracy"), value: formattedAccuracy)
            }
        }
        .orbitPanel()
    }

    private func nearestServerSection(server: ServerNode, distanceKm: Double) -> some View {
        let distanceText = L10n.tr("location.distance_km", Int(distanceKm.rounded()))
        return Button {
            dismiss()
            viewModel.focusOnServer(server, openDetail: true)
        } label: {
            HStack(spacing: 12) {
                ProviderIcon(provider: server.provider, size: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.tr("location.nearest_server"))
                        .font(.caption)
                        .foregroundStyle(OrbitStyle.muted)
                    Text(server.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(distanceText)
                    .font(.footnote.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(OrbitStyle.muted)
            }
            .orbitPanel()
        }
        .buttonStyle(.plain)
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(OrbitStyle.muted)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(.subheadline, design: .monospaced, weight: .medium))
                .foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
        }
    }
}
