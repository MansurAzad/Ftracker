// সিঙ্ক সংঘাত (P2 — সিঙ্কের প্রস্তুতি)।
//
// একই রেকর্ডের একই ফিল্ড দুই জায়গায় আলাদা বদলালে এই সারি
// তৈরি হয় — local_value (এই ফোনের মান) ও remote_value
// (অন্য জায়গার মান) পাশাপাশি থাকে। ব্যবহারকারী যেটি বেছে
// নেয়, chosen-এ 'local' / 'remote' বসে ও resolvedAt-এ
// সময় বসে; তার আগে দুটোই null থাকে।
//
// fromJson সবসময় defensive: পুরোনো ব্যাকআপে না-থাকা কী থাকলে
// ডিফল্ট মান বসে, কখনো throw করে না।

String _s(dynamic v, [String d = '']) => v == null ? d : v.toString();

DateTime? _dtOrNull(dynamic v) {
  if (v == null) return null;
  if (v is String && v.isEmpty) return null;
  return DateTime.tryParse(v.toString());
}

DateTime _dt(dynamic v) {
  if (v == null) return DateTime.now();
  final parsed = DateTime.tryParse(v.toString());
  return parsed ?? DateTime.now();
}

class SyncConflict {
  final String id;
  final String entityType;
  final String entityId;
  final String fieldName;

  /// এই ফোনের মান (স্ট্রিং আকারে সংরক্ষিত)।
  final String localValue;

  /// অন্য জায়গার মান (স্ট্রিং আকারে সংরক্ষিত)।
  final String remoteValue;

  /// মীমাংসা: 'local' / 'remote' — মীমাংসা না হলে null।
  final String? chosen;

  /// মীমাংসার সময় — মীমাংসা না হলে null।
  final DateTime? resolvedAt;
  final DateTime createdAt;

  const SyncConflict({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.fieldName,
    this.localValue = '',
    this.remoteValue = '',
    this.chosen,
    this.resolvedAt,
    required this.createdAt,
  });

  /// মীমাংসা হয়েছে কি না।
  bool get isResolved => chosen != null;

  SyncConflict copyWith({
    String? chosen,
    DateTime? resolvedAt,
  }) =>
      SyncConflict(
        id: id,
        entityType: entityType,
        entityId: entityId,
        fieldName: fieldName,
        localValue: localValue,
        remoteValue: remoteValue,
        chosen: chosen ?? this.chosen,
        resolvedAt: resolvedAt ?? this.resolvedAt,
        createdAt: createdAt,
      );

  /// ডাটাবেজের সারি (snake_case কলাম) থেকে।
  factory SyncConflict.fromMap(Map<String, dynamic> m) => SyncConflict(
        id: _s(m['id']),
        entityType: _s(m['entity_type']),
        entityId: _s(m['entity_id']),
        fieldName: _s(m['field_name']),
        localValue: _s(m['local_value']),
        remoteValue: _s(m['remote_value']),
        chosen: (m['chosen'] as String?)?.isEmpty == true
            ? null
            : m['chosen'] as String?,
        resolvedAt: _dtOrNull(m['resolved_at']),
        createdAt: _dt(m['created_at']),
      );

  /// ডাটাবেজের সারিতে লেখার ম্যাপ (snake_case কলাম)।
  Map<String, dynamic> toMap() => {
        'id': id,
        'entity_type': entityType,
        'entity_id': entityId,
        'field_name': fieldName,
        'local_value': localValue,
        'remote_value': remoteValue,
        'chosen': chosen,
        'resolved_at': resolvedAt?.toIso8601String(),
        'created_at': createdAt.toIso8601String(),
      };

  /// ব্যাকআপ JSON (camelCase কী) থেকে।
  factory SyncConflict.fromJson(Map<String, dynamic> j) =>
      SyncConflict.fromMap({
        'id': j['id'],
        'entity_type': j['entityType'],
        'entity_id': j['entityId'],
        'field_name': j['fieldName'],
        'local_value': j['localValue'],
        'remote_value': j['remoteValue'],
        'chosen': j['chosen'],
        'resolved_at': j['resolvedAt'],
        'created_at': j['createdAt'],
      });

  /// ব্যাকআপ JSON-এ লেখার ম্যাপ (camelCase কী)।
  Map<String, dynamic> toJson() => {
        'id': id,
        'entityType': entityType,
        'entityId': entityId,
        'fieldName': fieldName,
        'localValue': localValue,
        'remoteValue': remoteValue,
        'chosen': chosen,
        'resolvedAt': resolvedAt?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
      };
}
