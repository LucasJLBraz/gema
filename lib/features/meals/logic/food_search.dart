import '../../../core/utils/text_normalization.dart';

/// Something eaten before that quick add can fill in. The numbers of a product
/// are per 100 g.
class FoodHit {
  const FoodHit({
    required this.name,
    required this.time,
    required this.kcal,
    this.protein = 0,
    this.carb = 0,
    this.fat = 0,
    this.isProduct = false,
  });

  final String name;
  final DateTime time;
  final double kcal;
  final double protein;
  final double carb;
  final double fat;
  final bool isProduct;
}

const _minLetters = 2;
const _maxHits = 4;

/// Up to 4 hits whose name has [query]: one per name (the newest), names that
/// start with it first, then by recency.
List<FoodHit> searchFoodHits(List<FoodHit> all, String query) {
  final wanted = normalizeText(query);
  if (wanted.length < _minLetters) return const [];
  final newest = [...all]..sort((a, b) => b.time.compareTo(a.time));
  final seen = <String>{};
  final prefix = <FoodHit>[];
  final inner = <FoodHit>[];
  for (final hit in newest) {
    final name = normalizeText(hit.name);
    if (!name.contains(wanted) || !seen.add(name)) continue;
    (name.startsWith(wanted) ? prefix : inner).add(hit);
  }
  return [...prefix, ...inner].take(_maxHits).toList();
}
