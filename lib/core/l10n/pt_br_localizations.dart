import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// The app's only language. Pickers, dialogs, text selection and screen reader
/// labels of Material come from here, with 24-hour time.
// ponytail: covers what this app shows. Swap for flutter_localizations if a
// second language ever shows up.
const gemaLocale = Locale('pt', 'BR');

const gemaLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  _MaterialDelegate(),
  _CupertinoDelegate(),
];

class _MaterialDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  const _MaterialDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'pt';

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      Future.value(const _PtBrMaterial());

  @override
  bool shouldReload(_MaterialDelegate old) => false;
}

/// No Cupertino widget is on screen; this only satisfies `MaterialApp`.
class _CupertinoDelegate extends LocalizationsDelegate<CupertinoLocalizations> {
  const _CupertinoDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'pt';

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      DefaultCupertinoLocalizations.load(locale);

  @override
  bool shouldReload(_CupertinoDelegate old) => false;
}

const _months = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

/// Monday first, as in [DateTime.weekday].
const _weekdays = [
  'segunda-feira',
  'terça-feira',
  'quarta-feira',
  'quinta-feira',
  'sexta-feira',
  'sábado',
  'domingo',
];

String _two(int n) => n.toString().padLeft(2, '0');
String _month(DateTime d) => _months[d.month - 1].substring(0, 3);
String _weekday(DateTime d) => _weekdays[d.weekday - 1];
String _short(DateTime d) => _weekday(d).substring(0, 3);

class _PtBrMaterial extends DefaultMaterialLocalizations {
  const _PtBrMaterial();

  // Time: always 24 hours.
  @override
  TimeOfDayFormat timeOfDayFormat({bool alwaysUse24HourFormat = false}) =>
      TimeOfDayFormat.HH_colon_mm;
  @override
  String formatHour(TimeOfDay t, {bool alwaysUse24HourFormat = false}) =>
      _two(t.hour);
  @override
  String formatTimeOfDay(TimeOfDay t, {bool alwaysUse24HourFormat = false}) =>
      '${_two(t.hour)}:${_two(t.minute)}';

  // Dates.
  @override
  String formatCompactDate(DateTime date) =>
      '${_two(date.day)}/${_two(date.month)}/${date.year}';
  @override
  String formatShortDate(DateTime date) =>
      '${date.day} de ${_month(date)} de ${date.year}';
  @override
  String formatMediumDate(DateTime date) =>
      '${_short(date)}, ${date.day} de ${_month(date)}';
  @override
  String formatFullDate(DateTime date) =>
      '${_weekday(date)}, ${date.day} de ${_months[date.month - 1]} '
      'de ${date.year}';
  @override
  String formatMonthYear(DateTime date) =>
      '${_months[date.month - 1]} de ${date.year}';
  @override
  String formatShortMonthDay(DateTime date) => '${date.day} de ${_month(date)}';
  @override
  DateTime? parseCompactDate(String? inputString) {
    final parts = inputString?.split('/');
    if (parts == null || parts.length != 3) return null;
    final day = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final year = int.tryParse(parts[2]);
    if (day == null || month == null || year == null || year < 1) return null;
    final date = DateTime(year, month, day);
    return date.month == month && date.day == day ? date : null;
  }

  @override
  List<String> get narrowWeekdays => const ['D', 'S', 'T', 'Q', 'Q', 'S', 'S'];
  @override
  String get dateHelpText => 'dd/mm/aaaa';
  @override
  String get dateInputLabel => 'Data';
  @override
  String get datePickerHelpText => 'Escolher data';
  @override
  String get unspecifiedDate => 'Data';
  @override
  String get selectYearSemanticsLabel => 'Escolher ano';
  @override
  String get invalidDateFormatLabel => 'Formato inválido.';
  @override
  String get dateOutOfRangeLabel => 'Fora do período.';
  @override
  String get calendarModeButtonLabel => 'Mudar para calendário';
  @override
  String get inputDateModeButtonLabel => 'Mudar para digitação';
  @override
  String get currentDateLabel => 'Hoje';
  @override
  String get selectedDateLabel => 'Selecionado';
  @override
  String get nextMonthTooltip => 'Próximo mês';
  @override
  String get previousMonthTooltip => 'Mês anterior';

  // Time picker.
  @override
  String get timePickerDialHelpText => 'Escolher horário';
  @override
  String get timePickerInputHelpText => 'Digitar horário';
  @override
  String get timePickerHourLabel => 'Hora';
  @override
  String get timePickerMinuteLabel => 'Minuto';
  @override
  String get timePickerHourModeAnnouncement => 'Escolher horas';
  @override
  String get timePickerMinuteModeAnnouncement => 'Escolher minutos';
  @override
  String get invalidTimeLabel => 'Digite um horário válido';
  @override
  String get dialModeButtonLabel => 'Mudar para o relógio';
  @override
  String get inputTimeModeButtonLabel => 'Mudar para digitação';

  // Buttons, menus and screen reader labels.
  @override
  String get okButtonLabel => 'OK';
  @override
  String get cancelButtonLabel => 'Cancelar';
  @override
  String get closeButtonLabel => 'Fechar';
  @override
  String get continueButtonLabel => 'Continuar';
  @override
  String get saveButtonLabel => 'Salvar';
  @override
  String get copyButtonLabel => 'Copiar';
  @override
  String get cutButtonLabel => 'Recortar';
  @override
  String get pasteButtonLabel => 'Colar';
  @override
  String get selectAllButtonLabel => 'Selecionar tudo';
  @override
  String get lookUpButtonLabel => 'Pesquisar';
  @override
  String get searchWebButtonLabel => 'Buscar na web';
  @override
  String get shareButtonLabel => 'Compartilhar';
  @override
  String get scanTextButtonLabel => 'Ler texto';
  @override
  String get backButtonTooltip => 'Voltar';
  @override
  String get closeButtonTooltip => 'Fechar';
  @override
  String get clearButtonTooltip => 'Limpar texto';
  @override
  String get deleteButtonTooltip => 'Excluir';
  @override
  String get moreButtonTooltip => 'Mais';
  @override
  String get showMenuTooltip => 'Abrir menu';
  @override
  String get popupMenuLabel => 'Menu';
  @override
  String get dialogLabel => 'Janela';
  @override
  String get alertDialogLabel => 'Alerta';
  @override
  String get bottomSheetLabel => 'Painel inferior';
  @override
  String get scrimLabel => 'Fundo';
  @override
  String scrimOnTapHint(String modalRouteContentName) =>
      'Fechar $modalRouteContentName';
  @override
  String get modalBarrierDismissLabel => 'Dispensar';
  @override
  String get menuDismissLabel => 'Fechar menu';
  @override
  String get expandedIconTapHint => 'Recolher';
  @override
  String get collapsedIconTapHint => 'Expandir';
  @override
  String get expandedHint => 'Recolhido';
  @override
  String get collapsedHint => 'Expandido';
  @override
  String tabLabel({required int tabIndex, required int tabCount}) =>
      'Guia $tabIndex de $tabCount';
}
