/// Controlled vocabularies for food classification shared between the
/// Gemini estimation prompts (`gemini_service.dart`) and the meal plan JSON
/// contract (`plan_parser.dart`).
const allowedFoodGroups = <String>{
  'proteina_animal',
  'proteina_vegetal',
  'laticinio',
  'graos_cereais',
  'tuberculo',
  'leguminosa',
  'vegetal',
  'fruta',
  'gordura_oleo',
  'doce_acucar',
  'bebida_calorica',
  'bebida_zero',
  'molho_condimento',
  'ultraprocessado',
  'outro',
};

const allowedPrepMethods = <String>{
  'cru',
  'cozido',
  'grelhado',
  'frito',
  'assado',
  'refogado',
  'no_vapor',
  'liquido',
  'desconhecido',
};

const allowedPurchaseAisles = <String>{
  'padaria',
  'hortifruti',
  'acougue',
  'laticinios',
  'mercearia',
  'outros',
};
