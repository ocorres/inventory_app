import SwiftUI
import SwiftData

@Model final class Location {
    var name: String
    init(_ name: String) { self.name = name }
}

@Model final class Vendor {
    var name: String
    var email: String
    var location: Location
    var orderDay: Int
    var deliveryDay: Int
    init(_ name: String, _ email: String, _ location: Location, _ order: Int, _ delivery: Int) {
        self.name = name
        self.email = email
        self.location = location
        orderDay = order
        deliveryDay = delivery
    }
    func dates(from date: Date) -> (order: Date, delivery: Date) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: date)
        let untilOrder = (orderDay - cal.component(.weekday, from: today) + 7) % 7
        let order = cal.date(byAdding: .day, value: untilOrder, to: today)!
        let delivery = cal.date(byAdding: .day, value: (deliveryDay - orderDay + 7) % 7, to: order)!
        return (order, delivery)
    }
}

@Model final class Item {
    var name: String
    var code: String
    var pack: Int
    var vendor: Vendor
    var fridge = ""
    var display = ""
    init(_ name: String, _ code: String, _ pack: Int, _ vendor: Vendor) {
        self.name = name
        self.code = code
        self.pack = pack
        self.vendor = vendor
    }
}

@main struct InventoryApp: App {
    var body: some Scene {
        WindowGroup { Home() }
            .modelContainer(for: [Location.self, Vendor.self, Item.self, Purchase.self])
    }
}

struct Home: View {
    @Environment(\.modelContext) var db
    @Query(sort: \Location.name) var locations: [Location]
    @State private var name = ""
    var body: some View {
        NavigationStack {
            Form {
                Section("Tiendas / Stores") {
                    ForEach(locations) { location in
                        NavigationLink(location.name) { Vendors(location: location) }
                    }
                }
                Section("Agregar tienda / Add store") {
                    TextField("Nombre / Name", text: $name)
                    Button("Agregar / Add") {
                        db.insert(Location(name.trimmingCharacters(in: .whitespacesAndNewlines)))
                        name = ""
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }.navigationTitle("Inventario / Inventory")
        }
    }
}

struct Vendors: View {
    let location: Location
    @Environment(\.modelContext) var db
    @Query(sort: \Vendor.name) var vendors: [Vendor]
    @State private var name = ""
    @State private var email = ""
    @State private var order = 2
    @State private var delivery = 6
    var body: some View {
        Form {
            Section("Proveedores / Vendors") {
                ForEach(vendors.filter { $0.location == location }) { vendor in
                    NavigationLink(vendor.name) { CountView(vendor: vendor) }
                }
            }
            Section("Agregar proveedor / Add vendor") {
                TextField("Nombre / Name", text: $name)
                TextField("Correo / Email", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                day("Pedido / Order", $order)
                day("Entrega / Delivery", $delivery)
                Button("Guardar / Save") {
                    db.insert(Vendor(name, email, location, order, delivery))
                    name = ""
                    email = ""
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }.navigationTitle(location.name)
    }
    func day(_ label: String, _ value: Binding<Int>) -> some View {
        Picker(label, selection: value) {
            ForEach(1...7, id: \.self) { index in
                Text(Calendar.current.weekdaySymbols[index - 1]).tag(index)
            }
        }
    }
}

struct CountView: View {
    let vendor: Vendor
    @Environment(\.modelContext) var db
    @Query(sort: \Item.name) var catalog: [Item]
    @State private var search = ""
    @State private var name = ""
    @State private var code = ""
    @State private var pack = "1"
    var items: [Item] { catalog.filter { $0.vendor == vendor } }
    var body: some View {
        Form {
            Section("Conteo en unidades / Count individual units") {
                ForEach(items.filter { search.isEmpty || ($0.name + " " + $0.code).localizedCaseInsensitiveContains(search) }) { item in
                    CountRow(item: item)
                }
            }
            DisclosureGroup("Agregar producto / Add product") {
                TextField("Producto / Product", text: $name)
                TextField("Código / Item code", text: $code)
                LabeledContent("Unidades por caja / Case size") { TextField("1", text: $pack).keyboardType(.numberPad) }
                Button("Guardar / Save") {
                    guard let size = Int(pack), size > 0 else { return }
                    db.insert(Item(name, code, size, vendor))
                    name = ""
                    code = ""
                    pack = "1"
                }.disabled(name.isEmpty || (Int(pack) ?? 0) < 1)
            }
            NavigationLink("Revisar pedido / Review order") { Review(vendor: vendor, items: items) }
                .disabled(items.isEmpty || items.contains { (Int($0.fridge) ?? -1) < 0 || (Int($0.display) ?? -1) < 0 })
        }.navigationTitle(vendor.name).searchable(text: $search)
    }
}

struct CountRow: View {
    @Bindable var item: Item
    var body: some View {
        VStack(alignment: .leading) {
            Text(item.name).font(.headline)
            LabeledContent("Refrigerador / Fridge") { TextField("—", text: $item.fridge) }
            LabeledContent("Vitrina / Display") { TextField("—", text: $item.display) }
            NavigationLink("Facturas / Invoices") { History(item: item) }
        }.keyboardType(.numberPad)
    }
}
