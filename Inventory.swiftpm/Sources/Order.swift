import SwiftUI
import SwiftData
import MessageUI

@Model final class Purchase {
    var item: Item
    var date: Date
    var units: Int
    var invoice: String
    init(item: Item, date: Date, units: Int, invoice: String) {
        self.item = item
        self.date = date
        self.units = units
        self.invoice = invoice
    }
}

struct History: View {
    let item: Item
    @Environment(\.modelContext) var db
    @Query(sort: \Purchase.date, order: .reverse) var history: [Purchase]
    @State private var date = Date()
    @State private var units = ""
    @State private var invoice = ""
    var entries: [Purchase] { history.filter { $0.item == item } }
    var body: some View {
        Form {
            Section("Factura anterior / Past invoice") {
                DatePicker("Fecha / Date", selection: $date, in: ...Date(), displayedComponents: .date)
                TextField("Número de factura / Invoice number", text: $invoice)
                TextField("Unidades recibidas / Units received", text: $units).keyboardType(.numberPad)
                Button("Guardar / Save") {
                    guard let count = Int(units), count > 0 else { return }
                    db.insert(Purchase(item: item, date: date, units: count, invoice: invoice))
                    units = ""
                    invoice = ""
                }.disabled(invoice.isEmpty || (Int(units) ?? 0) < 1 || entries.contains { $0.invoice == invoice })
            }
            ForEach(entries) { entry in
                LabeledContent(entry.invoice, value: "\(entry.units) · \(entry.date.formatted(date: .numeric, time: .omitted))")
            }.onDelete { offsets in
                let records = entries
                for i in offsets { db.delete(records[i]) }
            }
        }.navigationTitle(item.name)
    }
}

struct Review: View {
    let vendor: Vendor
    let items: [Item]
    @Query(sort: \Purchase.date) var history: [Purchase]
    @State private var overrides: [PersistentIdentifier: String] = [:]
    @State private var options = false
    @State private var mail = false
    @State private var file: DocumentFile?
    @State private var error = ""
    var dates: (order: Date, delivery: Date) { vendor.dates(from: Date()) }

    // Estimate the rate between receipt dates, excluding the opening receipt.
    func rate(_ item: Item) -> Double? {
        let records = history.filter { $0.item == item }
        guard let first = records.first, let last = records.last else { return nil }
        let cal = Calendar.current
        let start = cal.startOfDay(for: first.date)
        let end = cal.startOfDay(for: last.date)
        let days = cal.dateComponents([.day], from: start, to: end).day ?? 0
        guard days > 0 else { return nil }
        let units = records.filter { !cal.isDate($0.date, inSameDayAs: start) }.reduce(0.0) { $0 + Double($1.units) }
        return units / Double(days)
    }
    var lead: Int {
        Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: dates.delivery).day ?? 0
    }
    func suggestion(_ item: Item) -> String {
        guard let daily = rate(item) else { return "" }
        let remaining = max(0, Double(Int(item.fridge) ?? 0) + Double(Int(item.display) ?? 0) - daily * Double(lead))
        return String(format: "%.0f", ceil(max(0, daily * 7 - remaining) / Double(item.pack)))
    }
    func quantity(_ item: Item) -> String { overrides[item.persistentModelID] ?? suggestion(item) }
    var orderText: String {
        let lines = items.filter { (Int(quantity($0)) ?? 0) > 0 }.map {
            "\($0.code)  \($0.name) — \(quantity($0)) cajas / cases × \($0.pack)"
        }
        return (["Pedido / Order", vendor.location.name, vendor.name,
                 "Pedido / Order: " + dates.order.formatted(date: .abbreviated, time: .omitted),
                 "Entrega / Delivery: " + dates.delivery.formatted(date: .abbreviated, time: .omitted), ""] + lines).joined(separator: "\n")
    }
    var body: some View {
        Form {
            Text(vendor.location.name + " · " + vendor.name)
            LabeledContent("Entrega / Delivery", value: dates.delivery.formatted(date: .abbreviated, time: .omitted))
            ForEach(items) { item in
                VStack(alignment: .leading) {
                    Text(item.name).font(.headline)
                    if let daily = rate(item) {
                        Text(String(format: "%.1f unidades/día · units/day", daily))
                        if daily * Double(lead) > Double(Int(item.fridge) ?? 0) + Double(Int(item.display) ?? 0) {
                            Text("Posible faltante antes de entrega / May run out before delivery").foregroundStyle(.orange)
                        }
                    } else {
                        Text("Ingrese cajas a pedir / Enter cases to order").font(.caption)
                    }
                    LabeledContent("Cajas / Cases × \(item.pack)") {
                        TextField("—", text: Binding(get: { quantity(item) }, set: { overrides[item.persistentModelID] = $0 })).keyboardType(.numberPad)
                    }
                }
            }
            Section("Vista previa / Preview") { Text(orderText) }
            Button("Generar / Generate") { options = true }
                .disabled(items.contains { (Int(quantity($0)) ?? -1) < 0 } || !items.contains { (Int(quantity($0)) ?? 0) > 0 })
                .confirmationDialog("Generar / Generate", isPresented: $options) {
                    Button("PDF · Compartir / Share") {
                        do { file = try DocumentFile(orderText) } catch { self.error = error.localizedDescription }
                    }
                    Button("Correo / Email") {
                        if MFMailComposeViewController.canSendMail() { mail = true }
                        else { error = "Configure Mail o comparta el PDF / Set up Mail or share the PDF." }
                    }
                }
        }.navigationTitle("Revisar / Review")
            .sheet(item: $file) { ShareDocument(url: $0.url) }
            .sheet(isPresented: $mail) { MailOrder(address: vendor.email, bodyText: orderText) }
            .alert("Aviso / Notice", isPresented: Binding(get: { !error.isEmpty }, set: { if !$0 { error = "" } })) { Button("OK") { error = "" } } message: { Text(error) }
    }
}

struct DocumentFile: Identifiable {
    let id = UUID()
    let url: URL
    init(_ text: String) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("Pedido-\(id).pdf")
        let bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        let formatter = UISimpleTextPrintFormatter(text: text)
        formatter.font = .systemFont(ofSize: 15)
        let pages = OrderPages()
        pages.addPrintFormatter(formatter, startingAtPageAt: 0)
        try UIGraphicsPDFRenderer(bounds: bounds).writePDF(to: url) { output in
            for index in 0..<pages.numberOfPages {
                output.beginPage()
                pages.drawPage(at: index, in: bounds)
            }
        }
    }
}
final class OrderPages: UIPrintPageRenderer {
    override var paperRect: CGRect { CGRect(x: 0, y: 0, width: 612, height: 792) }
    override var printableRect: CGRect { paperRect.insetBy(dx: 40, dy: 40) }
}
struct ShareDocument: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
struct MailOrder: UIViewControllerRepresentable {
    let address: String
    let bodyText: String
    @Environment(\.dismiss) var dismiss
    final class Delegate: NSObject, MFMailComposeViewControllerDelegate {
        var done: () -> Void
        init(done: @escaping () -> Void) { self.done = done }
        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) { done() }
    }
    func makeCoordinator() -> Delegate { Delegate { dismiss() } }
    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        if !address.isEmpty { controller.setToRecipients([address]) }
        controller.setSubject("Pedido / Order")
        controller.setMessageBody(bodyText, isHTML: false)
        return controller
    }
    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}
}
