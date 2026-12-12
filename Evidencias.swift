import SwiftUI
import AppKit
import PDFKit
import UniformTypeIdentifiers

private enum Level: String, CaseIterable, Identifiable {
    case a = "A", m = "M", b = "B"
    var id: String { rawValue }
    var label: String {
        switch self { case .a: return "Alto"; case .m: return "Medio"; case .b: return "Bajo" }
    }
    var color: Color {
        switch self { case .a: return .green; case .m: return .orange; case .b: return .blue }
    }
}

private struct Selection {
    let url: URL
    let pages: Int
}

private struct EvidenceError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private struct Notice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

@main
struct EvidenciasApp: App {
    var body: some Scene {
        WindowGroup("Evidencias académicas") {
            EvidenceView().frame(minWidth: 690, minHeight: 650)
        }
        .windowStyle(DefaultWindowStyle())
        .commands { CommandGroup(replacing: .newItem) {} }
    }
}

private struct EvidenceView: View {
    @AppStorage("subject") private var subject = "AVT"
    @AppStorage("students") private var students = 3
    @AppStorage("folder") private var folder = ""
    @AppStorage("kind") private var kind = "T"
    @State private var number = "1"
    @State private var smallOne = "A"
    @State private var smallTwo = "AB"
    @State private var selections: [Level: Selection] = [:]
    @State private var notice: Notice?
    @State private var lastSaved: URL?
    @State private var dropTarget: Level?

    private var levels: [Level] {
        let code = students == 1 ? smallOne : students == 2 ? smallTwo : "AMB"
        return Level.allCases.filter { code.contains($0.rawValue) }
    }
    private var acronym: String { subject.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
    private var validSubject: Bool { acronym.range(of: "^[A-Z0-9]+$", options: .regularExpression) != nil }
    private var validNumber: Int? { guard let n = Int(number), n > 0 else { return nil }; return n }
    private var filename: String {
        guard validSubject, let n = validNumber else { return "Completa los datos de la evidencia" }
        return "\(kind)\(n)\(acronym)\(levels.map(\.rawValue).joined()).pdf"
    }
    private var ready: Bool { validSubject && validNumber != nil && students > 0 && !folder.isEmpty && levels.allSatisfy { selections[$0] != nil } }
    private var totalPages: Int { levels.compactMap { selections[$0]?.pages }.reduce(0, +) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 19) {
                HStack(spacing: 14) {
                    Image(systemName: "doc.on.doc.fill").font(.system(size: 32)).foregroundColor(.accentColor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Evidencias académicas").font(.system(size: 26, weight: .semibold))
                        Text("Organiza y une tareas y exámenes en el formato de entrega.").foregroundColor(.secondary)
                    }
                    Spacer()
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0").font(.caption).foregroundColor(.secondary)
                }
                GroupBox(label: Label("Datos de la evidencia", systemImage: "list.bullet.rectangle")) {
                    VStack(alignment: .leading, spacing: 13) {
                        HStack(alignment: .top, spacing: 20) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Materia").font(.subheadline.weight(.medium))
                                TextField("AVT, MC, ED…", text: $subject).textFieldStyle(.roundedBorder)
                                if !validSubject { Text("Usa letras A–Z o números.").font(.caption).foregroundColor(.red) }
                            }
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Tipo").font(.subheadline.weight(.medium))
                                Picker("Tipo", selection: $kind) {
                                    Text("Tarea").tag("T")
                                    Text("Examen").tag("E")
                                }.pickerStyle(.segmented).labelsHidden()
                            }.frame(width: 200)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Número").font(.subheadline.weight(.medium))
                                TextField("1", text: $number).textFieldStyle(.roundedBorder).frame(width: 85)
                            }
                        }
                        HStack {
                            Text("Alumnos del grupo")
                            TextField("3", value: $students, formatter: integerFormatter).textFieldStyle(.roundedBorder).frame(width: 85)
                            Stepper("", value: $students, in: 1...10000).labelsHidden()
                            Spacer()
                            Text(students >= 3 ? "3 evidencias representativas" : students == 2 ? "2 evidencias" : "1 evidencia").foregroundColor(.secondary).font(.callout)
                        }
                        if students == 1 {
                            Picker("Nivel", selection: $smallOne) {
                                Text("Alto").tag("A"); Text("Medio").tag("M"); Text("Bajo").tag("B")
                            }.pickerStyle(.segmented)
                        } else if students == 2 {
                            Picker("Niveles", selection: $smallTwo) {
                                Text("Alto y medio").tag("AM"); Text("Alto y bajo").tag("AB"); Text("Medio y bajo").tag("MB")
                            }.pickerStyle(.segmented)
                        } else if students < 1 {
                            Text("El número de alumnos debe ser positivo.").foregroundColor(.red).font(.caption)
                        }
                    }.padding(9)
                }
                GroupBox(label: Label("Archivos de evidencia", systemImage: "doc.text")) {
                    VStack(spacing: 9) {
                        ForEach(levels) { level in fileRow(level) }
                        HStack {
                            Text("Orden de unión: \(levels.map(\.label).joined(separator: " → "))")
                            Spacer()
                            Text("\(totalPages) páginas seleccionadas")
                        }.font(.caption).foregroundColor(.secondary)
                    }.padding(9)
                }
                GroupBox(label: Label("Destino", systemImage: "folder")) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(folder.isEmpty ? "Selecciona una carpeta de salida" : folder).lineLimit(2).truncationMode(.middle)
                            Text("La carpeta se recuerda para la siguiente evidencia.").font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Elegir carpeta…", action: selectFolder)
                    }.padding(9)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("ARCHIVO RESULTANTE").font(.caption.weight(.semibold)).foregroundColor(.secondary)
                    HStack {
                        Image(systemName: "doc.badge.plus").font(.title2).foregroundColor(.accentColor)
                        Text(filename).font(.system(.title3, design: .monospaced).weight(.medium)).textSelection(.enabled)
                        Spacer()
                        Button("Generar PDF", action: generate).keyboardShortcut(.defaultAction).controlSize(.large).buttonStyle(.borderedProminent).disabled(!ready)
                    }
                    HStack {
                        if let saved = lastSaved {
                            Label("Guardado: \(saved.lastPathComponent)", systemImage: "checkmark.circle.fill").foregroundColor(.green).lineLimit(1)
                            Button("Mostrar en Finder") { NSWorkspace.shared.activateFileViewerSelecting([saved]) }
                        } else {
                            Text("Los PDF originales no se modifican.").foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Siguiente evidencia") { newEvidence() }
                        Button("Limpiar archivos") { selections.removeAll(); lastSaved = nil }
                    }.font(.caption)
                }.padding(14).background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.07)))
            }.padding(24)
        }
        .onChange(of: levels.map(\.rawValue).joined()) { _ in
            selections = selections.filter { levels.contains($0.key) }
        }
        .alert(item: $notice) { n in Alert(title: Text(n.title), message: Text(n.message), dismissButton: .default(Text("Aceptar"))) }
    }

    private var integerFormatter: NumberFormatter {
        let f = NumberFormatter(); f.numberStyle = .none; f.allowsFloats = false; return f
    }

    private func fileRow(_ level: Level) -> some View {
        HStack(spacing: 12) {
            Text(level.rawValue).font(.headline).foregroundColor(level.color)
                .frame(width: 30, height: 30).background(level.color.opacity(0.12)).cornerRadius(7)
            VStack(alignment: .leading, spacing: 3) {
                Text("Desempeño \(level.label.lowercased())").font(.subheadline.weight(.medium))
                if let file = selections[level] {
                    Text("\(file.url.lastPathComponent)  ·  \(file.pages) pág.").font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.middle).help(file.url.path)
                } else {
                    Text("Arrastra un PDF aquí o selecciónalo.").font(.caption).foregroundColor(.secondary)
                }
            }
            Spacer()
            if selections[level] != nil {
                Button { selections.removeValue(forKey: level) } label: { Image(systemName: "xmark.circle") }.buttonStyle(.borderless).help("Quitar PDF")
            }
            Button(selections[level] == nil ? "Seleccionar…" : "Cambiar…") { chooseFile(level) }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(dropTarget == level ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(dropTarget == level ? Color.accentColor : Color.clear, lineWidth: 1.5))
        .onDrop(of: [UTType.fileURL], isTargeted: Binding(get: { dropTarget == level }, set: { active in if active { dropTarget = level } else if dropTarget == level { dropTarget = nil } })) { providers in
            guard providers.count == 1, let provider = providers.first else {
                notice = Notice(title: "Selecciona un PDF por nivel", message: "Arrastra un solo archivo a cada fila."); return false
            }
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                var url: URL?
                if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                else if let value = item as? URL { url = value }
                DispatchQueue.main.async {
                    if let url = url, self.levels.contains(level) { self.assign(url, to: level) }
                }
            }
            return true
        }
    }

    private func chooseFile(_ level: Level) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]; panel.allowsMultipleSelection = false
        panel.canChooseFiles = true; panel.canChooseDirectories = false
        panel.message = "Selecciona el PDF de desempeño \(level.label.lowercased())."
        if let previous = selections[level] { panel.directoryURL = previous.url.deletingLastPathComponent() }
        else if let previous = selections.values.first { panel.directoryURL = previous.url.deletingLastPathComponent() }
        if panel.runModal() == .OK, let url = panel.url { assign(url, to: level) }
    }

    private func assign(_ url: URL, to level: Level) {
        do {
            let normalized = url.standardizedFileURL.resolvingSymlinksInPath()
            if selections.contains(where: { $0.key != level && $0.value.url.standardizedFileURL.resolvingSymlinksInPath() == normalized }) {
                throw EvidenceError(message: "Este PDF ya está asignado a otro nivel.")
            }
            let doc = try loadPDF(url)
            selections[level] = Selection(url: url, pages: doc.pageCount)
        } catch { notice = Notice(title: "No se pudo seleccionar el PDF", message: error.localizedDescription) }
    }

    private func loadPDF(_ url: URL) throws -> PDFDocument {
        guard url.isFileURL, url.pathExtension.lowercased() == "pdf", let doc = PDFDocument(url: url) else {
            throw EvidenceError(message: "No se pudo abrir \(url.lastPathComponent) como PDF.")
        }
        guard !doc.isLocked, doc.pageCount > 0 else { throw EvidenceError(message: "\(url.lastPathComponent) está bloqueado o no tiene páginas.") }
        return doc
    }

    private func selectFolder() {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.allowsMultipleSelection = false; panel.canCreateDirectories = true
        if !folder.isEmpty { panel.directoryURL = URL(fileURLWithPath: folder) }
        if panel.runModal() == .OK, let url = panel.url { folder = url.path }
    }

    private func newEvidence() {
        if let n = validNumber, n < Int.max { number = String(n + 1) } else { number = "1" }
        selections.removeAll(); lastSaved = nil
    }

    private func generate() {
        guard ready else { return }
        let inputs = levels.compactMap { selections[$0]?.url }
        let dest = URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent(filename)
        let fm = FileManager.default
        let temporary = dest.deletingLastPathComponent().appendingPathComponent(".evidencias-\(UUID().uuidString).pdf")
        defer { try? fm.removeItem(at: temporary) }
        do {
            let canonical = dest.standardizedFileURL.resolvingSymlinksInPath()
            guard !inputs.contains(where: { $0.standardizedFileURL.resolvingSymlinksInPath() == canonical }) else {
                throw EvidenceError(message: "El destino coincide con uno de los PDF originales. Elige otra carpeta.")
            }
            let exists = fm.fileExists(atPath: dest.path)
            if exists {
                let alert = NSAlert(); alert.messageText = "El archivo ya existe"; alert.informativeText = "¿Reemplazar \(filename)?"
                alert.addButton(withTitle: "Cancelar"); alert.addButton(withTitle: "Reemplazar")
                guard alert.runModal() == .alertSecondButtonReturn else { return }
            }
            let docs = try inputs.map { try loadPDF($0) }
            let expectedPages = docs.map(\.pageCount).reduce(0, +)
            if inputs.count == 1 {
                try fm.copyItem(at: inputs[0], to: temporary)
            } else {
                let merged = PDFDocument()
                for doc in docs {
                    for i in 0..<doc.pageCount {
                        guard let page = doc.page(at: i)?.copy() as? PDFPage else { throw EvidenceError(message: "No se pudo copiar la página \(i + 1).") }
                        merged.insert(page, at: merged.pageCount)
                    }
                }
                guard merged.write(to: temporary) else { throw EvidenceError(message: "No se pudo escribir el PDF. Revisa los permisos de la carpeta.") }
            }
            guard let check = PDFDocument(url: temporary), check.pageCount == expectedPages else { throw EvidenceError(message: "El número de páginas del resultado no coincide con el esperado.") }
            if exists { _ = try fm.replaceItemAt(dest, withItemAt: temporary) }
            else { try fm.moveItem(at: temporary, to: dest) }
            lastSaved = dest
            notice = Notice(title: "PDF generado correctamente", message: "\(filename)\n\(inputs.count) evidencia(s) · \(expectedPages) páginas\n\n\(folder)")
        } catch { notice = Notice(title: "No se pudo generar el PDF", message: error.localizedDescription) }
    }
}
