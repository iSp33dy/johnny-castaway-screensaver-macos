import SwiftUI
import AppKit

struct JohnnyConfigView: View {

    @ObservedObject var prefs: JohnnyPrefs
    var showStory: Bool = true
    var onCancel: () -> Void
    var onSave: () -> Void

    @State private var tab = 0
    @State private var confirmResetStory = false

    var body: some View {
        VStack(spacing: 0) {
            header

            Picker("", selection: $tab) {
                Text("Bild").tag(0)
                Text("Zeit & Ton").tag(1)
                if showStory {
                    Text("Geschichte").tag(2)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 6)

            Form {
                Section {
                    switch tab {
                    case 0:
                        imageOptions
                    case 1:
                        timeOptions
                    default:
                        storyOptions
                    }
                }
            }
            .formStyle(.grouped)
            .frame(height: 318)

            footer
        }
        .frame(width: 560, height: 574)
        .alert("Geschichte zurücksetzen?", isPresented: $confirmResetStory) {
            Button("Abbrechen", role: .cancel) {}
            Button("Zurücksetzen", role: .destructive) {
                prefs.resetStory()
            }
        } message: {
            Text("Der gespeicherte Fortschritt wird gelöscht. Die Insel beginnt wieder mit Tag 1.")
        }
    }

    // MARK: - Tabs

    @ViewBuilder
    private var imageOptions: some View {
        Toggle(isOn: $prefs.crt) {
            labeled("Retro-CRT", "Weiche Phosphor-Röhre statt scharfer Pixel")
        }
        Toggle(isOn: $prefs.clouds) {
            labeled("Wolken ziehen", "Die Wolke über der Insel driftet langsam")
        }
        Toggle(isOn: $prefs.waves) {
            labeled("Wellen", "Die Original-Brandung am Strand")
        }
        Toggle(isOn: $prefs.ambient) {
            labeled("Ambientes Licht", "Warmer Schein in den Rändern")
        }
        Toggle(isOn: $prefs.vignette) {
            labeled("Vignette", "Sanfte Abdunklung zum Bildrand")
        }
    }

    @ViewBuilder
    private var timeOptions: some View {
        Toggle(isOn: $prefs.sound) {
            labeled("Ton", "Wellen, Möwen und kleine Katastrophen")
        }
        Picker(selection: $prefs.timeMode) {
            ForEach(JohnnyPrefs.timeModes, id: \.id) { mode in
                Text(mode.title).tag(mode.id)
            }
        } label: {
            labeled("Tageszeit", "Original-Reihenfolge oder lokale Uhr")
        }
        .onChange(of: prefs.timeMode) { _ in prefs.save() }
        Picker(selection: $prefs.holiday) {
            ForEach(JohnnyPrefs.holidays, id: \.id) { holiday in
                Text(holiday.title).tag(holiday.id)
            }
        } label: {
            labeled("Feiertage", "Dekoration passend zum Kalender")
        }
        .onChange(of: prefs.holiday) { _ in prefs.save() }
        Toggle(isOn: $prefs.clock) {
            labeled("Uhr", "Datum und Uhrzeit unten rechts")
        }
        Text("Die Original-Reihenfolge lässt Johnny die Tageszeit selbst wählen; die lokale Uhr folgt deinem Mac.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 2)
    }

    @ViewBuilder
    private var storyOptions: some View {
        Toggle(isOn: $prefs.storyAuto) {
            labeled("Automatisch fortsetzen", "Ein Kapitel pro Kalendertag, elf Tage lang")
        }
        if !prefs.storyAuto {
            Picker(selection: $prefs.storyDay) {
                ForEach(1...11, id: \.self) { day in
                    Text("Tag \(day)").tag(day)
                }
            } label: {
                labeled("Festhalten bei", "Johnny bleibt auf diesem Kapitel")
            }
        }
        HStack {
            Text("Aktueller Stand")
            Spacer()
            Text("Tag \(prefs.storyAuto ? prefs.currentStoryDay : prefs.storyDay) von 11")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        ProgressView(value: Double(prefs.storyAuto ? prefs.currentStoryDay : prefs.storyDay), total: 11)
            .padding(.vertical, 2)
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Geschichte zurücksetzen")
                Text("Beginnt wieder mit Tag 1")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Zurücksetzen…") {
                confirmResetStory = true
            }
        }
        Text("Der Fortschritt bleibt über Neustarts und Ruhepausen hinweg erhalten.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 2)
    }

    // MARK: - Chrome

    private var header: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [
                    Color(red: 0.07, green: 0.24, blue: 0.26),
                    Color(red: 0.01, green: 0.04, blue: 0.05),
                ],
                startPoint: .topLeading,
                endPoint: .bottom
            )
            .frame(height: 140)

            RadialGradient(
                colors: [Color(red: 0.18, green: 0.48, blue: 0.47).opacity(0.42), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 380
            )
            .frame(height: 140)

            HStack(alignment: .bottom, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Johnny Castaway")
                        .font(.system(size: 30, weight: .semibold, design: .serif))
                        .foregroundStyle(Color(red: 0.94, green: 0.88, blue: 0.75))
                    Text("Insel-Bildschirmschoner für macOS")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(0.8)
                        .foregroundStyle(.white.opacity(0.64))
                }
                Spacer(minLength: 0)
                if let image = previewImage {
                    Image(nsImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: 150, height: 112)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .strokeBorder(.white.opacity(0.16), lineWidth: 0.5)
                        )
                        .shadow(color: .black.opacity(0.55), radius: 10, y: 4)
                        .padding(.trailing, 20)
                }
            }
            .padding(.leading, 22)
            .padding(.bottom, 12)
        }
        .frame(width: 560, height: 140)
        .clipped()
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button("Auf Standard zurücksetzen") {
                prefs.restoreDefaults()
            }
            Spacer()
            Button("Abbrechen", action: onCancel)
                .keyboardShortcut(.cancelAction)
            Button("Sichern", action: onSave)
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 13)
        .background(.bar)
    }

    private func labeled(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var previewImage: NSImage? {
        guard let url = Bundle(for: JohnnyPrefs.self).url(forResource: "preview", withExtension: "png") else {
            return nil
        }
        return NSImage(contentsOf: url)
    }
}
