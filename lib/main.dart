import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SonTarihProApp());
}

class Product {
  Product({
    required this.id,
    required this.name,
    required this.barcode,
    required this.quantity,
    required this.expiry,
    this.note = '',
  });

  final String id;
  final String name;
  final String barcode;
  final int quantity;
  final DateTime expiry;
  final String note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'barcode': barcode,
        'quantity': quantity,
        'expiry': expiry.toIso8601String(),
        'note': note,
      };

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'],
        name: j['name'],
        barcode: j['barcode'] ?? '',
        quantity: j['quantity'],
        expiry: DateTime.parse(j['expiry']),
        note: j['note'] ?? '',
      );
}

class ProductStore extends ChangeNotifier {
  static const _key = 'son_tarih_products_v1';
  final List<Product> products = [];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      final list = jsonDecode(raw) as List;
      products
        ..clear()
        ..addAll(list.map((e) => Product.fromJson(e)));
    }
    notifyListeners();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _key, jsonEncode(products.map((p) => p.toJson()).toList()));
    notifyListeners();
  }

  Future<void> add(Product p) async {
    products.add(p);
    await _save();
  }

  Future<void> remove(String id) async {
    products.removeWhere((p) => p.id == id);
    await _save();
  }

  Future<void> update(Product p) async {
    final i = products.indexWhere((x) => x.id == p.id);
    if (i >= 0) products[i] = p;
    await _save();
  }

  int get expired => products.where((p) => daysLeft(p.expiry) < 0).length;
  int get soon => products
      .where((p) => daysLeft(p.expiry) >= 0 && daysLeft(p.expiry) <= 30)
      .length;
  int get totalUnits => products.fold(0, (s, p) => s + p.quantity);
}

int daysLeft(DateTime date) {
  final today = DateTime.now();
  return DateTime(date.year, date.month, date.day)
      .difference(DateTime(today.year, today.month, today.day))
      .inDays;
}

class SonTarihProApp extends StatefulWidget {
  const SonTarihProApp({super.key});
  @override
  State<SonTarihProApp> createState() => _SonTarihProAppState();
}

class _SonTarihProAppState extends State<SonTarihProApp> {
  final store = ProductStore();
  bool ready = false;

  @override
  void initState() {
    super.initState();
    store.load().then((_) => setState(() => ready = true));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Son Tarih Pro',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF176B5B)),
            useMaterial3: true,
            scaffoldBackgroundColor: const Color(0xFFF5F7F6)),
        home: ready
            ? HomePage(store: store)
            : const Scaffold(body: Center(child: CircularProgressIndicator())),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.store});
  final ProductStore store;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  String search = '';

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final filtered = s.products
        .where((p) =>
            p.name.toLowerCase().contains(search.toLowerCase()) ||
            p.barcode.contains(search))
        .toList()
      ..sort((a, b) => a.expiry.compareTo(b.expiry));

    return Scaffold(
      appBar: AppBar(
          title: const Text('SON TARİH PRO',
              style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: .5)),
          actions: [
            IconButton(
                tooltip: 'Barkod okut',
                icon: const Icon(Icons.qr_code_scanner),
                onPressed: () => _scan(context))
          ]),
      body: AnimatedBuilder(
          animation: s,
          builder: (context, _) {
            if (tab == 1) return _productList(filtered);
            if (tab == 2) return _reports();
            return _dashboard(filtered);
          }),
      floatingActionButton: tab == 2
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _addProduct(),
              icon: const Icon(Icons.add),
              label: const Text('Ürün ekle')),
      bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (v) => setState(() => tab = v),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.dashboard_outlined),
                selectedIcon: Icon(Icons.dashboard),
                label: 'Özet'),
            NavigationDestination(
                icon: Icon(Icons.inventory_2_outlined),
                selectedIcon: Icon(Icons.inventory_2),
                label: 'Ürünler'),
            NavigationDestination(
                icon: Icon(Icons.analytics_outlined),
                selectedIcon: Icon(Icons.analytics),
                label: 'Raporlar'),
          ]),
    );
  }

  Widget _dashboard(List<Product> items) {
    final s = widget.store;
    final sorted = [...s.products]..sort((a, b) => a.expiry.compareTo(b.expiry));
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [Color(0xFF125B50), Color(0xFF26947C)]),
              borderRadius: BorderRadius.circular(22)),
          child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Stoklarınız kontrol altında',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.bold)),
                SizedBox(height: 6),
                Text('Ürünleri ve son kullanma tarihlerini tek yerden yönetin.',
                    style: TextStyle(color: Colors.white70)),
              ])),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
            child: _stat('Ürün çeşidi', '${s.products.length}',
                Icons.inventory_2, Colors.blue)),
        const SizedBox(width: 10),
        Expanded(
            child: _stat(
                'Yaklaşan SKT', '${s.soon}', Icons.schedule, Colors.orange)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
            child: _stat('Tarihi geçen', '${s.expired}', Icons.warning_amber,
                Colors.red)),
        const SizedBox(width: 10),
        Expanded(
            child: _stat(
                'Toplam adet', '${s.totalUnits}', Icons.widgets, Colors.teal)),
      ]),
      const SizedBox(height: 22),
      const Text('Öncelikli ürünler',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      if (sorted.isEmpty)
        _empty('Henüz ürün eklenmedi',
            'Başlamak için Ürün ekle düğmesine dokunun.')
      else
        ...sorted.take(5).map(_productTile),
      const SizedBox(height: 80),
    ]);
  }

  Widget _stat(String title, String value, IconData icon, Color color) =>
      Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color),
            const SizedBox(height: 10),
            Text(value,
                style:
                    const TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
            Text(title,
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
          ]));

  Widget _productList(List<Product> items) =>
      ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
            decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Ürün veya barkod ara',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none)),
            onChanged: (v) => setState(() => search = v)),
        const SizedBox(height: 12),
        if (items.isEmpty)
          _empty('Ürün bulunamadı',
              'Arama ölçütünü değiştirin veya yeni ürün ekleyin.')
        else
          ...items.map(_productTile),
        const SizedBox(height: 80),
      ]);

  Widget _productTile(Product p) {
    final d = daysLeft(p.expiry);
    final Color c = d < 0
        ? Colors.red
        : d <= 7
            ? Colors.deepOrange
            : d <= 30
                ? Colors.orange
                : Colors.green;
    final String status = d < 0
        ? '${-d} gün önce geçti'
        : d == 0
            ? 'Bugün son gün'
            : '$d gün kaldı';
    return Card(
        color: Colors.white,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        child: ListTile(
            leading: CircleAvatar(
