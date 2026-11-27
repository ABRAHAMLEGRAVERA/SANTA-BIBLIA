import SwiftUI
import UIKit

struct ShareVerseSheet: View {
    @EnvironmentObject private var vm: BibliaViewModel
    @Environment(\.dismiss) private var dismiss

    let verseText: String
    let reference: String
    let versionName: String

    @State private var selectedStyle: VerseCardStyle = .claro
    @State private var renderedImage: UIImage?
    @State private var activityItems: [Any] = []
    @State private var showNativeShare = false

    var body: some View {
        let palette = vm.settings.theme.palette

        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("TEXTO FORMATEADO")
                            .font(.caption.weight(.bold))
                            .foregroundColor(palette.accent)
                        Text("«\(verseText)»\n— \(reference) (\(versionName))")
                            .font(.body)
                            .foregroundColor(palette.textPrimary)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(palette.cardBackground)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.divider, lineWidth: 1))
                            .cornerRadius(12)

                        HStack(spacing: 10) {
                            Button {
                                UIPasteboard.general.string = "\(verseText)\n— \(reference) (\(versionName))"
                                dismiss()
                            } label: {
                                Label("Copiar versículo", systemImage: "doc.on.doc")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(palette.cardBackground)
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.divider, lineWidth: 1))
                                    .cornerRadius(10)
                            }
                            .buttonStyle(.plain)

                            Button {
                                activityItems = ["\(verseText)\n— \(reference) (\(versionName))"]
                                showNativeShare = true
                            } label: {
                                Label("Compartir texto", systemImage: "square.and.arrow.up")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(palette.accent)
                                    .cornerRadius(10)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 12) {
                        Text("TARJETA VISUAL PARA COMPARTIR")
                            .font(.caption.weight(.bold))
                            .foregroundColor(palette.accent)

                        Picker("Estilo", selection: $selectedStyle) {
                            ForEach(VerseCardStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: selectedStyle) { _ in
                            regenerateCard()
                        }

                        if let img = renderedImage {
                            Image(uiImage: img)
                                .resizable()
                                .aspectRatio(1, contentMode: .fit)
                                .frame(maxWidth: 360)
                                .cornerRadius(14)
                                .frame(maxWidth: .infinity)
                        }

                        Button {
                            if let img = renderedImage {
                                activityItems = [img, "\(reference) (\(versionName))"]
                                showNativeShare = true
                            }
                        } label: {
                            Label("Compartir tarjeta como imagen", systemImage: "photo.on.rectangle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(palette.accent)
                                .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("Compartir Pasaje")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                regenerateCard()
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cerrar") { dismiss() }
                }
            }
            .sheet(isPresented: $showNativeShare) {
                ShareSheetRepresentable(activityItems: activityItems)
            }
        }
        .navigationViewStyle(.stack)
    }

    private func regenerateCard() {
        renderedImage = VerseShareCardRenderer.renderCard(
            verseText: verseText,
            reference: reference,
            versionName: versionName,
            style: selectedStyle
        )
    }
}
