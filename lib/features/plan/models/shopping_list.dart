import 'package:isar/isar.dart';

part 'shopping_list.g.dart';

@collection
class ShoppingList {
  Id id = Isar.autoIncrement;
  late DateTime createdAt;
  late DateTime startsOn;
  late int days;
  late String planRef;
  late String configJson; // rodízio escolhido
  List<ShoppingItem> items = [];
}

@embedded
class ShoppingItem {
  String? foodId; // null = item manual
  String name = '';
  String aisle = 'outros';
  double? grams;
  double? quantity;
  String? unit;
  bool adLibitum = false;
  bool checked = false;
}
