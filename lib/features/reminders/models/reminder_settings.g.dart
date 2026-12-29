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
    r'customTimeMinutes': PropertySchema(
      id: 0,
      name: r'customTimeMinutes',
      type: IsarType.long,
    ),
    r'enabled': PropertySchema(
      id: 1,
      name: r'enabled',
      type: IsarType.bool,
    ),
    r'leadMinutes': PropertySchema(
      id: 2,
      name: r'leadMinutes',
      type: IsarType.long,
    ),
    r'leadMinutesList': PropertySchema(
      id: 3,
      name: r'leadMinutesList',
      type: IsarType.longList,
    ),
    r'slotId': PropertySchema(
      id: 4,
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
  {
    final value = object.leadMinutesList;
    if (value != null) {
      bytesCount += 3 + value.length * 8;
    }
  }
  bytesCount += 3 + object.slotId.length * 3;
  return bytesCount;
}

void _planReminderSettingSerialize(
  PlanReminderSetting object,
  IsarWriter writer,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  writer.writeLong(offsets[0], object.customTimeMinutes);
  writer.writeBool(offsets[1], object.enabled);
  writer.writeLong(offsets[2], object.leadMinutes);
  writer.writeLongList(offsets[3], object.leadMinutesList);
  writer.writeString(offsets[4], object.slotId);
}

PlanReminderSetting _planReminderSettingDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = PlanReminderSetting();
  object.customTimeMinutes = reader.readLongOrNull(offsets[0]);
  object.enabled = reader.readBool(offsets[1]);
  object.id = id;
  object.leadMinutes = reader.readLong(offsets[2]);
  object.leadMinutesList = reader.readLongList(offsets[3]);
  object.slotId = reader.readString(offsets[4]);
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
      return (reader.readLongOrNull(offset)) as P;
    case 1:
      return (reader.readBool(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readLongList(offset)) as P;
    case 4:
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
      customTimeMinutesIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNull(
        property: r'customTimeMinutes',
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      customTimeMinutesIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNotNull(
        property: r'customTimeMinutes',
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      customTimeMinutesEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'customTimeMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      customTimeMinutesGreaterThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'customTimeMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      customTimeMinutesLessThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'customTimeMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      customTimeMinutesBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'customTimeMinutes',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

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
      leadMinutesListIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNull(
        property: r'leadMinutesList',
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNotNull(
        property: r'leadMinutesList',
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListElementEqualTo(int value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'leadMinutesList',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListElementGreaterThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'leadMinutesList',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListElementLessThan(
    int value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'leadMinutesList',
        value: value,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListElementBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'leadMinutesList',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListLengthEqualTo(int length) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'leadMinutesList',
        length,
        true,
        length,
        true,
      );
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListIsEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'leadMinutesList',
        0,
        true,
        0,
        true,
      );
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListIsNotEmpty() {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'leadMinutesList',
        0,
        false,
        999999,
        true,
      );
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListLengthLessThan(
    int length, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'leadMinutesList',
        0,
        true,
        length,
        include,
      );
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListLengthGreaterThan(
    int length, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'leadMinutesList',
        length,
        include,
        999999,
        true,
      );
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterFilterCondition>
      leadMinutesListLengthBetween(
    int lower,
    int upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.listLength(
        r'leadMinutesList',
        lower,
        includeLower,
        upper,
        includeUpper,
      );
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
      sortByCustomTimeMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'customTimeMinutes', Sort.asc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      sortByCustomTimeMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'customTimeMinutes', Sort.desc);
    });
  }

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
      thenByCustomTimeMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'customTimeMinutes', Sort.asc);
    });
  }

  QueryBuilder<PlanReminderSetting, PlanReminderSetting, QAfterSortBy>
      thenByCustomTimeMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'customTimeMinutes', Sort.desc);
    });
  }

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
      distinctByCustomTimeMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'customTimeMinutes');
    });
  }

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
      distinctByLeadMinutesList() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'leadMinutesList');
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

  QueryBuilder<PlanReminderSetting, int?, QQueryOperations>
      customTimeMinutesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'customTimeMinutes');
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

  QueryBuilder<PlanReminderSetting, List<int>?, QQueryOperations>
      leadMinutesListProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'leadMinutesList');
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
    r'beforeMeals': PropertySchema(
      id: 0,
      name: r'beforeMeals',
      type: IsarType.bool,
    ),
    r'bottleMl': PropertySchema(
      id: 1,
      name: r'bottleMl',
      type: IsarType.long,
    ),
    r'dailyGoalMl': PropertySchema(
      id: 2,
      name: r'dailyGoalMl',
      type: IsarType.long,
    ),
    r'enabled': PropertySchema(
      id: 3,
      name: r'enabled',
      type: IsarType.bool,
    ),
    r'endHour': PropertySchema(
      id: 4,
      name: r'endHour',
      type: IsarType.long,
    ),
    r'endMinute': PropertySchema(
      id: 5,
      name: r'endMinute',
      type: IsarType.long,
    ),
    r'intervalMinutes': PropertySchema(
      id: 6,
      name: r'intervalMinutes',
      type: IsarType.long,
    ),
    r'mealLeadMinutes': PropertySchema(
      id: 7,
      name: r'mealLeadMinutes',
      type: IsarType.long,
    ),
    r'mealMl': PropertySchema(
      id: 8,
      name: r'mealMl',
      type: IsarType.long,
    ),
    r'startHour': PropertySchema(
      id: 9,
      name: r'startHour',
      type: IsarType.long,
    ),
    r'startMinute': PropertySchema(
      id: 10,
      name: r'startMinute',
      type: IsarType.long,
    ),
    r'wakeMinutes': PropertySchema(
      id: 11,
      name: r'wakeMinutes',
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
  writer.writeBool(offsets[0], object.beforeMeals);
  writer.writeLong(offsets[1], object.bottleMl);
  writer.writeLong(offsets[2], object.dailyGoalMl);
  writer.writeBool(offsets[3], object.enabled);
  writer.writeLong(offsets[4], object.endHour);
  writer.writeLong(offsets[5], object.endMinute);
  writer.writeLong(offsets[6], object.intervalMinutes);
  writer.writeLong(offsets[7], object.mealLeadMinutes);
  writer.writeLong(offsets[8], object.mealMl);
  writer.writeLong(offsets[9], object.startHour);
  writer.writeLong(offsets[10], object.startMinute);
  writer.writeLong(offsets[11], object.wakeMinutes);
}

WaterReminderSetting _waterReminderSettingDeserialize(
  Id id,
  IsarReader reader,
  List<int> offsets,
  Map<Type, List<int>> allOffsets,
) {
  final object = WaterReminderSetting();
  object.beforeMeals = reader.readBool(offsets[0]);
  object.bottleMl = reader.readLongOrNull(offsets[1]);
  object.dailyGoalMl = reader.readLong(offsets[2]);
  object.enabled = reader.readBool(offsets[3]);
  object.endHour = reader.readLong(offsets[4]);
  object.endMinute = reader.readLong(offsets[5]);
  object.id = id;
  object.intervalMinutes = reader.readLong(offsets[6]);
  object.mealLeadMinutes = reader.readLongOrNull(offsets[7]);
  object.mealMl = reader.readLongOrNull(offsets[8]);
  object.startHour = reader.readLong(offsets[9]);
  object.startMinute = reader.readLong(offsets[10]);
  object.wakeMinutes = reader.readLongOrNull(offsets[11]);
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
      return (reader.readBool(offset)) as P;
    case 1:
      return (reader.readLongOrNull(offset)) as P;
    case 2:
      return (reader.readLong(offset)) as P;
    case 3:
      return (reader.readBool(offset)) as P;
    case 4:
      return (reader.readLong(offset)) as P;
    case 5:
      return (reader.readLong(offset)) as P;
    case 6:
      return (reader.readLong(offset)) as P;
    case 7:
      return (reader.readLongOrNull(offset)) as P;
    case 8:
      return (reader.readLongOrNull(offset)) as P;
    case 9:
      return (reader.readLong(offset)) as P;
    case 10:
      return (reader.readLong(offset)) as P;
    case 11:
      return (reader.readLongOrNull(offset)) as P;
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
      QAfterFilterCondition> beforeMealsEqualTo(bool value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'beforeMeals',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> bottleMlIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNull(
        property: r'bottleMl',
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> bottleMlIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNotNull(
        property: r'bottleMl',
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> bottleMlEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'bottleMl',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> bottleMlGreaterThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'bottleMl',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> bottleMlLessThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'bottleMl',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> bottleMlBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'bottleMl',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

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
      QAfterFilterCondition> mealLeadMinutesIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNull(
        property: r'mealLeadMinutes',
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealLeadMinutesIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNotNull(
        property: r'mealLeadMinutes',
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealLeadMinutesEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'mealLeadMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealLeadMinutesGreaterThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'mealLeadMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealLeadMinutesLessThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'mealLeadMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealLeadMinutesBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'mealLeadMinutes',
        lower: lower,
        includeLower: includeLower,
        upper: upper,
        includeUpper: includeUpper,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealMlIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNull(
        property: r'mealMl',
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealMlIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNotNull(
        property: r'mealMl',
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealMlEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'mealMl',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealMlGreaterThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'mealMl',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealMlLessThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'mealMl',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> mealMlBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'mealMl',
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

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> wakeMinutesIsNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNull(
        property: r'wakeMinutes',
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> wakeMinutesIsNotNull() {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(const FilterCondition.isNotNull(
        property: r'wakeMinutes',
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> wakeMinutesEqualTo(int? value) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.equalTo(
        property: r'wakeMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> wakeMinutesGreaterThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.greaterThan(
        include: include,
        property: r'wakeMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> wakeMinutesLessThan(
    int? value, {
    bool include = false,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.lessThan(
        include: include,
        property: r'wakeMinutes',
        value: value,
      ));
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting,
      QAfterFilterCondition> wakeMinutesBetween(
    int? lower,
    int? upper, {
    bool includeLower = true,
    bool includeUpper = true,
  }) {
    return QueryBuilder.apply(this, (query) {
      return query.addFilterCondition(FilterCondition.between(
        property: r'wakeMinutes',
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
      sortByBeforeMeals() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'beforeMeals', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByBeforeMealsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'beforeMeals', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByBottleMl() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'bottleMl', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByBottleMlDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'bottleMl', Sort.desc);
    });
  }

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
      sortByMealLeadMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mealLeadMinutes', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByMealLeadMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mealLeadMinutes', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByMealMl() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mealMl', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByMealMlDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mealMl', Sort.desc);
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

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByWakeMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'wakeMinutes', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      sortByWakeMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'wakeMinutes', Sort.desc);
    });
  }
}

extension WaterReminderSettingQuerySortThenBy
    on QueryBuilder<WaterReminderSetting, WaterReminderSetting, QSortThenBy> {
  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByBeforeMeals() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'beforeMeals', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByBeforeMealsDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'beforeMeals', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByBottleMl() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'bottleMl', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByBottleMlDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'bottleMl', Sort.desc);
    });
  }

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
      thenByMealLeadMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mealLeadMinutes', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByMealLeadMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mealLeadMinutes', Sort.desc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByMealMl() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mealMl', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByMealMlDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'mealMl', Sort.desc);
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

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByWakeMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'wakeMinutes', Sort.asc);
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QAfterSortBy>
      thenByWakeMinutesDesc() {
    return QueryBuilder.apply(this, (query) {
      return query.addSortBy(r'wakeMinutes', Sort.desc);
    });
  }
}

extension WaterReminderSettingQueryWhereDistinct
    on QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct> {
  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByBeforeMeals() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'beforeMeals');
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByBottleMl() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'bottleMl');
    });
  }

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
      distinctByMealLeadMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'mealLeadMinutes');
    });
  }

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByMealMl() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'mealMl');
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

  QueryBuilder<WaterReminderSetting, WaterReminderSetting, QDistinct>
      distinctByWakeMinutes() {
    return QueryBuilder.apply(this, (query) {
      return query.addDistinctBy(r'wakeMinutes');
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

  QueryBuilder<WaterReminderSetting, bool, QQueryOperations>
      beforeMealsProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'beforeMeals');
    });
  }

  QueryBuilder<WaterReminderSetting, int?, QQueryOperations>
      bottleMlProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'bottleMl');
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

  QueryBuilder<WaterReminderSetting, int?, QQueryOperations>
      mealLeadMinutesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'mealLeadMinutes');
    });
  }

  QueryBuilder<WaterReminderSetting, int?, QQueryOperations> mealMlProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'mealMl');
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

  QueryBuilder<WaterReminderSetting, int?, QQueryOperations>
      wakeMinutesProperty() {
    return QueryBuilder.apply(this, (query) {
      return query.addPropertyName(r'wakeMinutes');
    });
  }
}
