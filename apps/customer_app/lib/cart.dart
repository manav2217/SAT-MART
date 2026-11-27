import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:sat_core/sat_core.dart';

class CartLine {
  final Item item;
  int qty;
  CartLine(this.item, this.qty);
  double get total => item.price * qty;
}

class Cart extends ChangeNotifier {
  final Map<String, CartLine> _lines = {};

  List<CartLine> get lines => _lines.values.toList();
  bool get isEmpty => _lines.isEmpty;
  int get count => _lines.values.fold(0, (s, l) => s + l.qty);
  double get subtotal => _lines.values.fold(0.0, (s, l) => s + l.total);
  double get savings => _lines.values.fold(
      0.0,
      (s, l) =>
          s +
          (l.item.mrp > l.item.price
              ? (l.item.mrp - l.item.price) * l.qty
              : 0));

  int qtyOf(String itemId) => _lines[itemId]?.qty ?? 0;

  /// Returns false if the stock limit was hit.
  bool add(Item item) {
    final line = _lines[item.id];
    final current = line?.qty ?? 0;
    if (current + 1 > item.stock) return false;
    if (line == null) {
      _lines[item.id] = CartLine(item, 1);
    } else {
      line.qty++;
    }
    notifyListeners();
    return true;
  }

  void remove(Item item) {
    final line = _lines[item.id];
    if (line == null) return;
    line.qty--;
    if (line.qty <= 0) _lines.remove(item.id);
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    notifyListeners();
  }

  List<Map<String, dynamic>> toOrderPayload() =>
      _lines.values.map((l) => {'item_id': l.item.id, 'qty': l.qty}).toList();
}
