import '../../../core/utils/text_normalization.dart';
import '../models/meal_plan.dart';

/// Generic plan foods ("Fruta", "Legumes cozidos (3 a 4 tipos)") that the
/// shopping list resolves into concrete, buyable products.
enum MarketFamily { fruta, legumes, salada, suco, boi, peixe }

/// Average supermarket weights (raw, unpeeled). They are estimates.
/// A product is either counted in [unit]s of [gramsPerUnit], or bought by
/// weight when [unit] is null.
class MarketProduct {
  const MarketProduct(
    this.id,
    this.name, {
    this.unit,
    this.gramsPerUnit,
    this.unitsPerPortion,
    this.gramsPerPortion,
    this.juiceGramsPerMl,
    this.match,
  });

  final String id;
  final String name;
  final String? unit;
  final double? gramsPerUnit;

  /// Fruit counted in units: units that make one portion.
  final double? unitsPerPortion;

  /// Fruit bought by weight: grams that make one portion.
  final double? gramsPerPortion;

  /// Grams of fruit needed per ml of juice.
  final double? juiceGramsPerMl;

  /// Normalized words that cite this product in free text (default: name).
  final List<String>? match;

  bool get isUnit => unit != null && gramsPerUnit != null;

  List<String> get keys => match ?? [normalizeText(name)];
}

class MarketFamilyInfo {
  const MarketFamilyInfo({
    required this.productIds,
    required this.defaultCount,
    required this.title,
    required this.actionLabel,
    this.aisle,
  });

  /// Catalog order.
  final List<String> productIds;
  final int defaultCount;
  final String title;
  final String actionLabel;

  /// Fixed aisle; null uses the plan food's own aisle.
  final String? aisle;
}

/// Prefix of `ShoppingItem.foodId` for items resolved from the catalog.
const String marketIdPrefix = 'market:';

/// Grams of one egg, used to turn the egg count back into text.
const double marketEggGrams = 50;

/// Grams per portion when the plan does not say ("fruta, 1 porção").
const double marketDefaultPortionGrams = 130;

const Map<String, MarketProduct> marketProducts = {
  // Fruit
  'banana': MarketProduct(
    'banana',
    'Banana',
    unit: 'unidade',
    gramsPerUnit: 130,
    unitsPerPortion: 1,
  ),
  'maca': MarketProduct(
    'maca',
    'Maçã',
    unit: 'unidade',
    gramsPerUnit: 150,
    unitsPerPortion: 1,
  ),
  'laranja': MarketProduct(
    'laranja',
    'Laranja',
    unit: 'unidade',
    gramsPerUnit: 180,
    unitsPerPortion: 1,
    juiceGramsPerMl: 2.5,
  ),
  'mamao': MarketProduct(
    'mamao',
    'Mamão papaia',
    unit: 'unidade',
    gramsPerUnit: 450,
    unitsPerPortion: 0.5,
    match: ['mamao', 'mamoes'],
  ),
  'manga': MarketProduct(
    'manga',
    'Manga',
    unit: 'unidade',
    gramsPerUnit: 400,
    unitsPerPortion: 0.5,
  ),
  'pera': MarketProduct(
    'pera',
    'Pera',
    unit: 'unidade',
    gramsPerUnit: 160,
    unitsPerPortion: 1,
  ),
  'tangerina': MarketProduct(
    'tangerina',
    'Tangerina',
    unit: 'unidade',
    gramsPerUnit: 150,
    unitsPerPortion: 1,
    juiceGramsPerMl: 2.5,
  ),
  'goiaba': MarketProduct(
    'goiaba',
    'Goiaba',
    unit: 'unidade',
    gramsPerUnit: 170,
    unitsPerPortion: 1,
  ),
  'abacaxi': MarketProduct(
    'abacaxi',
    'Abacaxi',
    unit: 'unidade',
    gramsPerUnit: 1500,
    unitsPerPortion: 1 / 6,
    juiceGramsPerMl: 1.6,
  ),
  'melao': MarketProduct(
    'melao',
    'Melão',
    unit: 'unidade',
    gramsPerUnit: 1500,
    unitsPerPortion: 1 / 6,
    match: ['melao', 'meloes'],
  ),
  'morango': MarketProduct(
    'morango',
    'Morango',
    unit: 'bandeja',
    gramsPerUnit: 250,
    unitsPerPortion: 0.5,
  ),
  'kiwi': MarketProduct(
    'kiwi',
    'Kiwi',
    unit: 'unidade',
    gramsPerUnit: 90,
    unitsPerPortion: 2,
  ),
  'uva': MarketProduct('uva', 'Uva', gramsPerPortion: 130),
  'melancia': MarketProduct(
    'melancia',
    'Melancia',
    gramsPerPortion: 250,
    juiceGramsPerMl: 1.5,
  ),
  // Vegetables
  'cenoura': MarketProduct(
    'cenoura',
    'Cenoura',
    unit: 'unidade',
    gramsPerUnit: 120,
  ),
  'brocolis': MarketProduct(
    'brocolis',
    'Brócolis',
    unit: 'maço',
    gramsPerUnit: 400,
  ),
  'abobrinha': MarketProduct(
    'abobrinha',
    'Abobrinha',
    unit: 'unidade',
    gramsPerUnit: 250,
  ),
  'beterraba': MarketProduct(
    'beterraba',
    'Beterraba',
    unit: 'unidade',
    gramsPerUnit: 170,
  ),
  'couve_flor': MarketProduct(
    'couve_flor',
    'Couve-flor',
    unit: 'unidade',
    gramsPerUnit: 800,
    match: ['couve-flor', 'couve flor'],
  ),
  'chuchu': MarketProduct(
    'chuchu',
    'Chuchu',
    unit: 'unidade',
    gramsPerUnit: 250,
  ),
  'berinjela': MarketProduct(
    'berinjela',
    'Berinjela',
    unit: 'unidade',
    gramsPerUnit: 300,
  ),
  'abobora': MarketProduct('abobora', 'Abóbora'),
  'vagem': MarketProduct('vagem', 'Vagem'),
  'quiabo': MarketProduct('quiabo', 'Quiabo'),
  // Salad
  'alface': MarketProduct('alface', 'Alface', unit: 'pé', gramsPerUnit: 250),
  'tomate': MarketProduct(
    'tomate',
    'Tomate',
    unit: 'unidade',
    gramsPerUnit: 120,
  ),
  'pepino': MarketProduct(
    'pepino',
    'Pepino',
    unit: 'unidade',
    gramsPerUnit: 250,
  ),
  'cebola': MarketProduct(
    'cebola',
    'Cebola',
    unit: 'unidade',
    gramsPerUnit: 130,
  ),
  'rucula': MarketProduct('rucula', 'Rúcula', unit: 'maço', gramsPerUnit: 150),
  'agriao': MarketProduct('agriao', 'Agrião', unit: 'maço', gramsPerUnit: 200),
  'repolho': MarketProduct(
    'repolho',
    'Repolho',
    unit: 'unidade',
    gramsPerUnit: 1000,
  ),
  // Juice only
  'maracuja': MarketProduct(
    'maracuja',
    'Maracujá',
    unit: 'unidade',
    gramsPerUnit: 120,
    juiceGramsPerMl: 0.4,
  ),
  'limao': MarketProduct(
    'limao',
    'Limão',
    unit: 'unidade',
    gramsPerUnit: 100,
    juiceGramsPerMl: 0.25,
    match: ['limao', 'limoes'],
  ),
  // Beef cuts
  'patinho': MarketProduct('patinho', 'Patinho'),
  'alcatra': MarketProduct('alcatra', 'Alcatra'),
  'coxao_mole': MarketProduct('coxao_mole', 'Coxão mole'),
  'maminha': MarketProduct('maminha', 'Maminha'),
  'musculo': MarketProduct('musculo', 'Músculo'),
  'lagarto': MarketProduct('lagarto', 'Lagarto'),
  'file_mignon': MarketProduct('file_mignon', 'Filé mignon'),
  // Fish
  'tilapia': MarketProduct('tilapia', 'Tilápia'),
  'merluza': MarketProduct('merluza', 'Merluza'),
  'pescada': MarketProduct('pescada', 'Pescada'),
  'corvina': MarketProduct('corvina', 'Corvina'),
  'robalo': MarketProduct('robalo', 'Robalo'),
};

const Map<MarketFamily, MarketFamilyInfo> marketFamilies = {
  MarketFamily.fruta: MarketFamilyInfo(
    productIds: [
      'banana',
      'maca',
      'laranja',
      'mamao',
      'manga',
      'pera',
      'tangerina',
      'goiaba',
      'abacaxi',
      'melao',
      'morango',
      'kiwi',
      'uva',
      'melancia',
    ],
    defaultCount: 4,
    title: 'Frutas',
    actionLabel: 'Trocar frutas',
    aisle: 'hortifruti',
  ),
  MarketFamily.legumes: MarketFamilyInfo(
    productIds: [
      'cenoura',
      'brocolis',
      'abobrinha',
      'beterraba',
      'couve_flor',
      'chuchu',
      'berinjela',
      'abobora',
      'vagem',
      'quiabo',
    ],
    defaultCount: 4,
    title: 'Legumes',
    actionLabel: 'Trocar legumes',
    aisle: 'hortifruti',
  ),
  MarketFamily.salada: MarketFamilyInfo(
    productIds: [
      'alface',
      'tomate',
      'pepino',
      'cebola',
      'rucula',
      'agriao',
      'cenoura',
      'repolho',
    ],
    defaultCount: 3,
    title: 'Salada',
    actionLabel: 'Trocar salada',
    aisle: 'hortifruti',
  ),
  MarketFamily.suco: MarketFamilyInfo(
    productIds: [
      'laranja',
      'tangerina',
      'abacaxi',
      'melancia',
      'maracuja',
      'limao',
    ],
    defaultCount: 1,
    title: 'Fruta do suco',
    actionLabel: 'Trocar fruta do suco',
    aisle: 'hortifruti',
  ),
  MarketFamily.boi: MarketFamilyInfo(
    productIds: [
      'patinho',
      'alcatra',
      'coxao_mole',
      'maminha',
      'musculo',
      'lagarto',
      'file_mignon',
    ],
    defaultCount: 1,
    title: 'Corte de carne',
    actionLabel: 'Escolher corte',
  ),
  MarketFamily.peixe: MarketFamilyInfo(
    productIds: ['tilapia', 'merluza', 'pescada', 'corvina', 'robalo'],
    defaultCount: 1,
    title: 'Peixe',
    actionLabel: 'Escolher peixe',
  ),
};

bool _hasWord(String normalized, String word) =>
    RegExp('(^|[^a-z])${RegExp.escape(word)}s?(?![a-z])').hasMatch(normalized);

bool _startsWithWord(String normalized, String word) =>
    RegExp('^${RegExp.escape(word)}s?(?![a-z])').hasMatch(normalized);

/// Products of [family] whose names appear in [text], in catalog order.
List<String> _productsCitedIn(MarketFamily family, Iterable<String> texts) {
  final normalized = [for (final t in texts) normalizeText(t)];
  return [
    for (final id in marketFamilies[family]!.productIds)
      if (marketProducts[id]!.keys.any(
        (k) => normalized.any((t) => _hasWord(t, k)),
      ))
        id,
  ];
}

/// Products cited in the food's own name ("Folhas" counts as alface).
List<String> marketNamedProductIds(PlanFood food, MarketFamily family) {
  final cited = _productsCitedIn(family, [food.name]).toList();
  if (family == MarketFamily.salada &&
      _hasWord(normalizeText(food.name), 'folhas') &&
      !cited.contains('alface')) {
    cited.insert(0, 'alface');
  }
  return cited;
}

/// Family of a generic plan [food], or null for a concrete food.
MarketFamily? detectMarketFamily(PlanFood food) {
  final name = normalizeText(food.name);
  final group = food.foodGroup;
  if (group == 'fruta' && _startsWithWord(name, 'fruta')) {
    return MarketFamily.fruta;
  }
  if (group == 'vegetal') {
    if (_hasWord(name, 'legume') || _hasWord(name, 'verdura')) {
      return MarketFamily.legumes;
    }
    if (_hasWord(name, 'salada') ||
        _hasWord(name, 'folhas') ||
        marketNamedProductIds(food, MarketFamily.salada).length >= 2) {
      return MarketFamily.salada;
    }
  }
  if (name.startsWith('suco de fruta') || name.startsWith('suco natural')) {
    return MarketFamily.suco;
  }
  if (group == 'proteina_animal') {
    if (name.contains('carne bovina') || name.contains('carne vermelha')) {
      return MarketFamily.boi;
    }
    if (_startsWithWord(name, 'peixe')) return MarketFamily.peixe;
  }
  return null;
}

/// Products of [family] the plan cites in slot notes or guidelines.
List<String> marketCitedProductIds(PlanDoc plan, MarketFamily family) {
  return _productsCitedIn(family, [
    for (final slot in plan.slots) ...slot.notes,
    for (final g in plan.guidelines) ...[g.title, ...g.items],
  ]);
}

/// Default products for generic [food]: plan-cited first, then catalog order.
/// Salads use the products named in the food instead.
List<String> defaultMarketChoices(
  PlanDoc plan,
  PlanFood food,
  MarketFamily family,
) {
  final info = marketFamilies[family]!;
  if (family == MarketFamily.salada) {
    final named = marketNamedProductIds(food, family);
    if (named.isNotEmpty) return named;
  }
  final chosen = <String>[
    ...marketCitedProductIds(plan, family),
  ].take(info.defaultCount).toList();
  for (final id in info.productIds) {
    if (chosen.length >= info.defaultCount) break;
    if (!chosen.contains(id)) chosen.add(id);
  }
  return [
    for (final id in info.productIds)
      if (chosen.contains(id)) id,
  ];
}

/// Package a concrete food is sold in.
class MarketPack {
  const MarketPack(this.unit, this.grams, {this.name, this.eggs = false});

  final String unit;
  final double grams;

  /// Shown instead of the plan food's name.
  final String? name;

  /// Sold by the dozen; the plan counts units of `gramsPerUnit`.
  final bool eggs;
}

/// Package for a concrete [food] the plan has no purchase unit for, or null.
MarketPack? marketPackFor(PlanFood food) {
  final purchase = food.purchase;
  if (purchase.adLibitum) return null;
  final name = normalizeText(food.name);
  if (_startsWithWord(name, 'ovo') && (purchase.gramsPerUnit ?? 0) > 0) {
    return const MarketPack('dúzia', 12 * marketEggGrams, eggs: true);
  }
  if (purchase.unit != null) return null;
  // Leading words first: "Leite de aveia" is milk.
  if (_startsWithWord(name, 'cafe')) {
    return const MarketPack('pacote de 250 g', 250);
  }
  if (_startsWithWord(name, 'iogurte')) {
    return const MarketPack('pote de 170 g', 170);
  }
  if (_startsWithWord(name, 'leite')) {
    return const MarketPack('caixa de 1 litro', 1000);
  }
  if (_hasWord(name, 'feijao') || _hasWord(name, 'arroz')) {
    return const MarketPack('pacote de 1 kg', 1000);
  }
  if (_hasWord(name, 'cuscuz') || _hasWord(name, 'flocao')) {
    return const MarketPack(
      'pacote de 500 g',
      500,
      name: 'Flocão de milho (cuscuz)',
    );
  }
  if (_hasWord(name, 'tapioca') ||
      name.contains('pao de forma') ||
      _hasWord(name, 'macarrao') ||
      _hasWord(name, 'aveia')) {
    return const MarketPack('pacote de 500 g', 500);
  }
  if (_hasWord(name, 'torrada')) {
    return const MarketPack('pacote de 140 g', 140);
  }
  if (_hasWord(name, 'atum')) return const MarketPack('lata', 120);
  if (_hasWord(name, 'requeijao') || name.contains('cream cheese')) {
    return const MarketPack('copo de 200 g', 200);
  }
  return null;
}

/// Package units (for "o plano usa ..." detail lines).
const Set<String> marketPackUnits = {
  'dúzia',
  'lata',
  'pacote de 1 kg',
  'pacote de 500 g',
  'pacote de 140 g',
  'pacote de 250 g',
  'copo de 200 g',
  'pote de 170 g',
  'caixa de 1 litro',
};
