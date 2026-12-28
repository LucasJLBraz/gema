// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reminder_settings.dart';

// **************************************************************************
// IsarCollectionGenerator
// **************************************************************************

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types

extension GetPlanReminderSettingCollection on Isar {
  IsarCollection<PlanReminderSetting> get planReminderSettings =>
      this.collection();
}

const PlanReminderSettingSchema = CollectionSchema(
  name: r'PlanReminderSetting',
  id: -5592324905809067481,
  properties: {
    r'enabled': PropertySchema(
      id: 0,
      name: r'enabled',
      type: IsarType.bool,
    ),
    r'leadMinutes': PropertySchema(
      id: 1,
      name: r'leadMinutes',
      type: IsarType.long,
    ),
    r'slotId': PropertySchema(
      id: 2,
      name: r'slotId',
      type: IsarType.string,
    )
  },
  estimateSize: _planReminderSettingEstimateSize,
  serialize: _planReminderSettingSerialize,
  deserialize: _planReminderSettingDeserialize,
  deserializeProp: _planReminderSettingDeserializeProp,
  idName: r'id',
  indexes: {
    r'slotId': IndexSchema(
      id: -665048265905431799,
      name: r'slotId',
      unique: true,
      replace: false,
      properties: [
        IndexPropertySchema(
          name: r'slotId',
          type: IndexType.hash,
          caseSensitive: true,
        )
      ],
    )
  },
  links: {},
  embeddedSchemas: {},
  getId: _planReminderSettingGetId,
  getLinks: _planReminderSettingGetLinks,
  attach: _planReminderSettingAttach,
  version: '3.1.0+1',
);

int _planReminderSettingEstimateSize(
  PlanReminderSetting object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  bytesCount += 3 + object.slotId.length * 3;
  return bytesCount;
}

void _planReminderSettingSerialize(
  PlanReminderSetting object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeBool(offsets[0], object.enabled);
  writer.writeLong(offsets[1], object.leadMinutes);
  writer.writeString(offsets[2], object.slotId);
}

PlanReminderSetting _planReminderSettingDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = PlanReminderSetting();
  object.enabled = reader.readBool(offsets[0]);
  object.id = id;
  object.leadMinutes = reader.readLong(offsets[1]);
  object.slotId = reader.readString(offsets[2]);
  return object;
}

P _planReminderSettingDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readBool(offset)) as P;
    case 1:
      return (reader.readLong(offset)) as P;
    case 2:
      return (reader.readString(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _planReminderSettingGetId(PlanReminderSetting object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _planReminderSettingGetLinks(
    PlanReminderSetting object) {
  return [];
}

void _planReminderSettingAttach(
    IsarCollection<dynamic> col, Id id, PlanReminderSetting object) {
  object.id = id;
}

extension PlanReminderSettingByIndex on IsarCollection<PlanReminderSetting> {
  Future<PlanReminderSetting?> getBySlotId(String slotId) {
    return getByIndex(r'slotId', [slotId]);
  }

  PlanReminderSetting? getBySlotIdSync(String slotId) {
    return getByIndexSync(r'slotId', [slotId]);
  }

  Future<bool> deleteBySlotId(String slotId) {
    return deleteByIndex(r'slotId', [slotId]);
  }

  bool deleteBySlotIdSync(String slotId) {
    return deleteByIndexSync(r'slotId', [slotId]);
  }

  Future<List<PlanReminderSetting?>> getAllBySlotId(List<String> slotIdValues) {
    final values = slotIdValues.map((e) => [e]).toList();
    return getAllByIndex(r'slotId', values);
  }

  List<PlanReminderSetting?> getAllBySlotIdSync(List<String> slotIdValues) {
    final values = slotIdValues.map((e) => [e]).toList();
    return getAllByIndexSync(r'slotId', values);
  }

  Future<int> deleteAllBySlotId(List<String> slotIdValues) {
    final values = slotIdValues.map((e) => [e]).toList();
    return deleteAllByIndex(r'slotId', values);
  }

  int deleteAllBySlotIdSync(List<String> slotIdValues) {
    final values = slotIdValues.map((e) => [e]).toList();
    return deleteAllByIndexSync(r'slotId', values);
  }

  Future<Id> putBySlotId(PlanReminderSetting object) {
    return putByIndex(r'slotId', object);
  }

  Id putBySlotIdSync(PlanReminderSetting object, {bool saveLinks = true}) {
    return putByIndexSync(r'slotId', object, saveLinks: saveLinks);
  }

  Future<List<Id>> putAllBySlotId(List<PlanReminderSetting> objects) {
    return putAllByIndex(r'slotId', objects);
  }

  List<Id> putAllBySlotIdSync(List<PlanReminderSetting> objects,
      {bool saveLinks = true}) {
    return putAllByIndexSync(r'slotId', objects, saveLinks: saveLinks);
  }
}

extension PlanReminderSettingQueryWhereSort
    on QueryBuilder<PlanReminderSetting, PlanReminderSetting, QWhere> {
  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterWhere> anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension PlanReminderSettingQueryWhere
    on QueryBuilder<PlanReminderSetting, PlanReminderSetting, QWhereClause> {
  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterWhereClause>
      idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(
        lower: id,
        upper: id,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterWhereClause>
      idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterWhereClause>
      idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterWhereClause>
      idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterWhereClause>
      idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(
        lower: lowerId,
        includeLower: includeLower,
        upper: upperId,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterWhereClause>
      slotIdEqualTo(String slotId) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IndexWhereClause.equalTo(
        indexName: r'slotId',
        value: [slotId],
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterWhereClause>
      slotIdNotEqualTo(String slotId) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(IndexWhereClause.between(
              indexName: r'slotId',
              lower: [],
              upper: [slotId],
              includeUpper: false,
            ))
            .addWhereClause(IndexWhereClause.between(
              indexName: r'slotId',
              lower: [slotId],
              includeLower: false,
              upper: [],
            ));
      } else {
        return query
            .addWhereClause(IndexWhereClause.between(
              indexName: r'slotId',
              lower: [slotId],
              includeLower: false,
              upper: [],
            ))
            .addWhereClause(IndexWhereClause.between(
              indexName: r'slotId',
              lower: [],
              upper: [slotId],
              includeUpper: false,
            ));
      }
    });
  }
}

extension PlanReminderSettingQueryFilter on QueryBuilder<PlanReminderSetting,
    PlanReminderSetting, QFilterCondition> {
  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      enabledEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'enabled',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'id',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      idGreaterThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'id',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      idLessThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'id',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'id',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'leadMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'leadMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'leadMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'leadMinutes',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdEqualTo(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'slotId',
        value: value,
        caseSensitive: caseSensitive,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdGreaterThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'slotId',
        value: value,
        caseSensitive: caseSensitive,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdLessThan(
    String value, {
    bool include = false,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'slotId',
        value: value,
        caseSensitive: caseSensitive,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdBetween(
    String lower,
    String upper, {
    bool includeLower = true,
    bool includeUpper = true,
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'slotId',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
        caseSensitive: caseSensitive,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdStartsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.startsWith(
        property: r'slotId',
        value: value,
        caseSensitive: caseSensitive,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdEndsWith(
    String value, {
    bool caseSensitive = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.endsWith(
        property: r'slotId',
        value: value,
        caseSensitive: caseSensitive,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdContains(String value, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.contains(
        property: r'slotId',
        value: value,
        caseSensitive: caseSensitive,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdMatches(String pattern, {bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.matches(
        property: r'slotId',
        wildcard: pattern,
        caseSensitive: caseSensitive,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'slotId',
        value: '',
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      slotIdIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        property: r'slotId',
        value: '',
      ));
    });
  }
}

extension PlanReminderSettingQueryObject on QueryBuilder<PlanReminderSetting,
    PlanReminderSetting, QFilterCondition> {}

extension PlanReminderSettingQueryLinks on QueryBuilder<PlanReminderSetting,
    PlanReminderSetting, QFilterCondition> {}

extension PlanReminderSettingQuerySortBy
    on QueryBuilder<PlanReminderSetting, PlanReminderSetting, QSortBy> {
  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      sortByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      sortByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      sortByLeadMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'leadMinutes', Sort.asc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      sortByLeadMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'leadMinutes', Sort.desc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      sortBySlotId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'slotId', Sort.asc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      sortBySlotIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'slotId', Sort.desc);
    });
  }
}

extension PlanReminderSettingQuerySortThenBy
    on QueryBuilder<PlanReminderSetting, PlanReminderSetting, QSortThenBy> {
  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      thenByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      thenByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      thenByLeadMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'leadMinutes', Sort.asc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      thenByLeadMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'leadMinutes', Sort.desc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      thenBySlotId() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'slotId', Sort.asc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      thenBySlotIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'slotId', Sort.desc);
    });
  }
}

extension PlanReminderSettingQueryWhereDistinct
    on QueryBuilder<PlanReminderSetting, PlanReminderSetting, QDistinct> {
  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QDistinct>
      distinctByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'enabled');
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QDistinct>
      distinctByLeadMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'leadMinutes');
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QDistinct>
      distinctBySlotId({bool caseSensitive = true}) {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'slotId', caseSensitive: caseSensitive);
    });
  }
}

extension PlanReminderSettingQueryProperty
    on QueryBuilder<PlanReminderSetting, PlanReminderSetting, QQueryProperty> {
  QueryBuilder<PlanReminderSetting, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<PlanReminderSetting, bool, QQueryOperations> enabledProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'enabled');
    });
  }

  QueryBuilder<PlanReminderSetting, int, QQueryOperations>
      leadMinutesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'leadMinutes');
    });
  }

  QueryBuilder<PlanReminderSetting, String, QQueryOperations> slotIdProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'slotId');
    });
  }
}

// coverage:ignore-file
// ignore_for_file: duplicate_ignore, non_constant_identifier_names, constant_identifier_names, invalid_use_of_protected_member, unnecessary_cast, prefer_const_constructors, lines_longer_than_80_chars, require_trailing_commas, inference_failure_on_function_invocation, unnecessary_parenthesis, unnecessary_raw_strings, unnecessary_null_checks, join_return_with_assignment, prefer_final_locals, avoid_js_rounded_ints, avoid_positional_boolean_parameters, always_specify_types

extension GetWaterReminderSettingCollection on Isar {
  IsarCollection<WaterReminderSetting> get waterReminderSettings =>
      this.collection();
}

const WaterReminderSettingSchema = CollectionSchema(
  name: r'WaterReminderSetting',
  id: -8807594189699005283,
  properties: {
    r'dailyGoalMl': PropertySchema(
      id: 0,
      name: r'dailyGoalMl',
      type: IsarType.long,
    ),
    r'enabled': PropertySchema(
      id: 1,
      name: r'enabled',
      type: IsarType.bool,
    ),
    r'endHour': PropertySchema(
      id: 2,
      name: r'endHour',
      type: IsarType.long,
    ),
    r'endMinute': PropertySchema(
      id: 3,
      name: r'endMinute',
      type: IsarType.long,
    ),
    r'intervalMinutes': PropertySchema(
      id: 4,
      name: r'intervalMinutes',
      type: IsarType.long,
    ),
    r'startHour': PropertySchema(
      id: 5,
      name: r'startHour',
      type: IsarType.long,
    ),
    r'startMinute': PropertySchema(
      id: 6,
      name: r'startMinute',
      type: IsarType.long,
    )
  },
  estimateSize: _waterReminderSettingEstimateSize,
  serialize: _waterReminderSettingSerialize,
  deserialize: _waterReminderSettingDeserialize,
  deserializeProp: _waterReminderSettingDeserializeProp,
  idName: r'id',
  indexes: {},
  links: {},
  embeddedSchemas: {},
  getId: _waterReminderSettingGetId,
  getLinks: _waterReminderSettingGetLinks,
  attach: _waterReminderSettingAttach,
  version: '3.1.0+1',
);

int _waterReminderSettingEstimateSize(
  WaterReminderSetting object,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  var bytesCount = offsets.last;
  return bytesCount;
}

void _waterReminderSettingSerialize(
  WaterReminderSetting object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeLong(offsets[0], object.dailyGoalMl);
  writer.writeBool(offsets[1], object.enabled);
  writer.writeLong(offsets[2], object.endHour);
  writer.writeLong(offsets[3], object.endMinute);
  writer.writeLong(offsets[4], object.intervalMinutes);
  writer.writeLong(offsets[5], object.startHour);
  writer.writeLong(offsets[6], object.startMinute);
}

WaterReminderSetting _waterReminderSettingDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = WaterReminderSetting();
  object.dailyGoalMl = reader.readLong(offsets[0]);
  object.enabled = reader.readBool(offsets[1]);
  object.endHour = reader.readLong(offsets[2]);
  object.endMinute = reader.readLong(offsets[3]);
  object.id = id;
  object.intervalMinutes = reader.readLong(offsets[4]);
  object.startHour = reader.readLong(offsets[5]);
  object.startMinute = reader.readLong(offsets[6]);
  return object;
}

P _waterReminderSettingDeserializeProp<P>(
  IsarReader reader,
  int propertyId,
  int offset,
  Map<Type, List<int>> allOffsets,
) {
  switch (propertyId) {
    case 0:
      return (reader.readLong(offset)) as P;
    case 1:
      return (reader.readBool(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readLong(offset)) as P;
    case 4:
      return (reader.readLong(offset)) as P;
    case 5:
      return (reader.readLong(offset)) as P;
    case 6:
      return (reader.readLong(offset)) as P;
    default:
      throw IsarError('Unknown property with id $propertyId');
  }
}

Id _waterReminderSettingGetId(WaterReminderSetting object) {
  return object.id;
}

List<IsarLinkBase<dynamic>> _waterReminderSettingGetLinks(
    WaterReminderSetting object) {
  return [];
}

void _waterReminderSettingAttach(
    IsarCollection<dynamic> col, Id id, WaterReminderSetting object) {
  object.id = id;
}

extension WaterReminderSettingQueryWhereSort
    on QueryBuilder<WaterReminderSetting, WaterReminderSetting, QWhere> {
  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterWhere>
      anyId() {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(const IdWhereClause.any());
    });
  }
}

extension WaterReminderSettingQueryWhere
    on QueryBuilder<WaterReminderSetting, WaterReminderSetting, QWhereClause> {
  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterWhereClause>
      idEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(
        lower: id,
        upper: id,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterWhereClause>
      idNotEqualTo(Id id) {
    return QueryBuilder.apply(this, (query) {
      if (query.whereSort == Sort.asc) {
        return query
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            )
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            );
      } else {
        return query
            .addWhereClause(
              IdWhereClause.greaterThan(lower: id, includeLower: false),
            )
            .addWhereClause(
              IdWhereClause.lessThan(upper: id, includeUpper: false),
            );
      }
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterWhereClause>
      idGreaterThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.greaterThan(lower: id, includeLower: include),
      );
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterWhereClause>
      idLessThan(Id id, {bool include = false}) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(
        IdWhereClause.lessThan(upper: id, includeUpper: include),
      );
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterWhereClause>
      idBetween(
    Id lowerId,
    Id upperId, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addWhereClause(IdWhereClause.between(
        lower: lowerId,
        includeLower: includeLower,
        upper: upperId,
        includeUpper: includeUpper,
      ));
    });
  }
}

extension WaterReminderSettingQueryFilter on QueryBuilder<WaterReminderSetting,
    WaterReminderSetting, QFilterCondition> {
  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> dailyGoalMlEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'dailyGoalMl',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> dailyGoalMlGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'dailyGoalMl',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> dailyGoalMlLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'dailyGoalMl',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> dailyGoalMlBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'dailyGoalMl',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> enabledEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'enabled',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> endHourEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'endHour',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> endHourGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'endHour',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> endHourLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'endHour',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> endHourBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'endHour',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> endMinuteEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'endMinute',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> endMinuteGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'endMinute',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> endMinuteLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'endMinute',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> endMinuteBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'endMinute',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> idEqualTo(Id value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'id',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> idGreaterThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'id',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> idLessThan(
    Id value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'id',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> idBetween(
    Id lower,
    Id upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'id',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> intervalMinutesEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'intervalMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> intervalMinutesGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'intervalMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> intervalMinutesLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'intervalMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> intervalMinutesBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'intervalMinutes',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> startHourEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'startHour',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> startHourGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'startHour',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> startHourLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'startHour',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> startHourBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'startHour',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> startMinuteEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'startMinute',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> startMinuteGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'startMinute',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> startMinuteLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'startMinute',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> startMinuteBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'startMinute',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }
}

extension WaterReminderSettingQueryObject on QueryBuilder<WaterReminderSetting,
    WaterReminderSetting, QFilterCondition> {}

extension WaterReminderSettingQueryLinks on QueryBuilder<WaterReminderSetting,
    WaterReminderSetting, QFilterCondition> {}

extension WaterReminderSettingQuerySortBy
    on QueryBuilder<WaterReminderSetting, WaterReminderSetting, QSortBy> {
  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByDailyGoalMl() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'dailyGoalMl', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByDailyGoalMlDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'dailyGoalMl', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByEndHour() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endHour', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByEndHourDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endHour', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByEndMinute() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endMinute', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByEndMinuteDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endMinute', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByIntervalMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'intervalMinutes', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByIntervalMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'intervalMinutes', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByStartHour() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startHour', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByStartHourDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startHour', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByStartMinute() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startMinute', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByStartMinuteDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startMinute', Sort.desc);
    });
  }
}

extension WaterReminderSettingQuerySortThenBy
    on QueryBuilder<WaterReminderSetting, WaterReminderSetting, QSortThenBy> {
  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByDailyGoalMl() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'dailyGoalMl', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByDailyGoalMlDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'dailyGoalMl', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByEnabledDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'enabled', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByEndHour() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endHour', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByEndHourDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endHour', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByEndMinute() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endMinute', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByEndMinuteDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'endMinute', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenById() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByIdDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'id', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByIntervalMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'intervalMinutes', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByIntervalMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'intervalMinutes', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByStartHour() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startHour', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByStartHourDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startHour', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByStartMinute() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startMinute', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByStartMinuteDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'startMinute', Sort.desc);
    });
  }
}

extension WaterReminderSettingQueryWhereDistinct
    on QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct> {
  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByDailyGoalMl() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'dailyGoalMl');
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByEnabled() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'enabled');
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByEndHour() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'endHour');
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByEndMinute() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'endMinute');
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByIntervalMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'intervalMinutes');
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByStartHour() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'startHour');
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByStartMinute() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'startMinute');
    });
  }
}

extension WaterReminderSettingQueryProperty on QueryBuilder<
    WaterReminderSetting, WaterReminderSetting, QQueryProperty> {
  QueryBuilder<WaterReminderSetting, int, QQueryOperations> idProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'id');
    });
  }

  QueryBuilder<WaterReminderSetting, int, QQueryOperations>
      dailyGoalMlProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'dailyGoalMl');
    });
  }

  QueryBuilder<WaterReminderSetting, bool, QQueryOperations> enabledProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'enabled');
    });
  }

  QueryBuilder<WaterReminderSetting, int, QQueryOperations> endHourProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'endHour');
    });
  }

  QueryBuilder<WaterReminderSetting, int, QQueryOperations>
      endMinuteProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'endMinute');
    });
  }

  QueryBuilder<WaterReminderSetting, int, QQueryOperations>
      intervalMinutesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'intervalMinutes');
    });
  }

  QueryBuilder<WaterReminderSetting, int, QQueryOperations>
      startHourProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'startHour');
    });
  }

  QueryBuilder<WaterReminderSetting, int, QQueryOperations>
      startMinuteProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'startMinute');
    });
  }
}
