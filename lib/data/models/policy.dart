// ব্র্যান্ড পলিসি, অডিট লগ, পার্টনার SLA সেটিং ও ব্যাকআপ
// রেকর্ডের মডেল (Phase 2)।
//
// নিয়ম: কোনো বানানো মান নেই — SLA দিন, পলিসির লেখা, ফি-র
// কারণ — সব ব্যবহারকারী বসাবেন; না জানা থাকলে খালি/null।
// fromJson সবসময় defensive: পুরোনো ব্যাকআপে না-থাকা কী থাকলে
// ডিফল্ট মান বসে, কখনো throw করে না।

String _s(dynamic v, [String d = '']) => v == null ? d : v.toString();

int? _iOrNull(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}

int _i(dynamic v, [int d = 0]) {
  if (v == null) return d;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? d;
}

DateTime _dt(dynamic v) {
  if (v == null) return DateTime.now();
  final parsed = DateTime.tryParse(v.toString());
  return parsed ?? DateTime.now();
}

DateTime? _dtOrNull(dynamic v) {
  if (v == null) return null;
  return DateTime.tryParse(v.toString());
}

/// একটি ব্র্যান্ডের পলিসি রেকর্ড — title/body ব্যবহারকারীর লেখা।
/// effectiveFrom: পলিসি কার্যকর হওয়ার তারিখ (না জানা থাকলে null)।
class Policy {
  final String id;
  final String brandId;
  final String title;
  final String body;
  final DateTime? effectiveFrom;
  final DateTime createdAt;

  const Policy({
    required this.id,
    required this.brandId,
    required this.title,
    this.body = '',
    this.effectiveFrom,
    required this.createdAt,
  });

  Policy copyWith({
    String? brandId,
    String? title,
    String? body,
    DateTime? effectiveFrom,
    bool clearEffectiveFrom = false,
  }) =>
      Policy(
        id: id,
        brandId: brandId ?? this.brandId,
        title: title ?? this.title,
        body: body ?? this.body,
        effectiveFrom:
            clearEffectiveFrom ? null : (effectiveFrom ?? this.effectiveFrom),
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'brandId': brandId,
        'title': title,
        'body': body,
        'effectiveFrom': effectiveFrom?.toIso8601String(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory Policy.fromJson(Map<String, dynamic> j) => Policy(
        id: _s(j['id']),
        brandId: _s(j['brandId']),
        title: _s(j['title']),
        body: _s(j['body']),
        effectiveFrom: _dtOrNull(j['effectiveFrom']),
        createdAt: _dt(j['createdAt']),
      );
}

/// অডিট লগের একটি সারি — append-only: তৈরি/বদল/মোছার হিসাব।
/// action: 'create' / 'update' / 'delete'। actor: ডিফল্ট 'manager'।
class AuditLogEntry {
  final String id;
  final String entityType;
  final String entityId;
  final String action;
  final String actor;
  final String detail;
  final DateTime createdAt;

  const AuditLogEntry({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.action,
    this.actor = 'manager',
    this.detail = '',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'entityType': entityType,
        'entityId': entityId,
        'action': action,
        'actor': actor,
        'detail': detail,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AuditLogEntry.fromJson(Map<String, dynamic> j) => AuditLogEntry(
        id: _s(j['id']),
        entityType: _s(j['entityType']),
        entityId: _s(j['entityId']),
        action: _s(j['action']),
        actor: _s(j['actor'], 'manager'),
        detail: _s(j['detail']),
        createdAt: _dt(j['createdAt']),
      );
}

/// এক ফাইন্যান্স পার্টনারের SLA সেটিং — চুক্তি দেখে ব্যবহারকারী
/// বসাবেন। slaDays না জানা থাকলে null (কখনো বানানো মান নয়)।
/// documentPath: চুক্তির ডকুমেন্টের ছবি/PDF-এর ফাইলের পথ
/// (Claim/IncentiveRule-এর documentPath-এর মতোই)।
/// পথটি partner_settings টেবিলের document_path কলামে (v4)
/// স্থায়ীভাবে জমা হয় — অ্যাপ বন্ধ করে খুললেও থাকে।
/// (নোট: শুধু ফাইলের পথ জমা হয়, ফাইলটি নিজে কপি হয় না —
/// ফোন থেকে ফাইলটি মুছলে পথটি আর খুলবে না।)
class PartnerSetting {
  final String partnerId;
  final int? slaDays;
  final String note;
  final String documentPath;

  const PartnerSetting({
    required this.partnerId,
    this.slaDays,
    this.note = '',
    this.documentPath = '',
  });

  PartnerSetting copyWith(
          {int? slaDays,
          bool clearSlaDays = false,
          String? note,
          String? documentPath}) =>
      PartnerSetting(
        partnerId: partnerId,
        slaDays: clearSlaDays ? null : (slaDays ?? this.slaDays),
        note: note ?? this.note,
        documentPath: documentPath ?? this.documentPath,
      );

  Map<String, dynamic> toJson() => {
        'partnerId': partnerId,
        'slaDays': slaDays,
        'note': note,
        'documentPath': documentPath,
      };

  factory PartnerSetting.fromJson(Map<String, dynamic> j) => PartnerSetting(
        partnerId: _s(j['partnerId']),
        slaDays: _iOrNull(j['slaDays']),
        note: _s(j['note']),
        documentPath: _s(j['documentPath']),
      );
}

/// অ্যাপে তৈরি একটি ব্যাকআপ ফাইলের মেটাডেটা (P1-10)।
/// checksum: ব্যাকআপ JSON-এর SHA-256 (খালি থাকলে যাচাই হয়নি)।
class BackupRecord {
  final String id;
  final String fileName;
  final DateTime createdAt;
  final int sizeBytes;
  final int recordCount;
  final int formatVersion;
  final String checksum;

  const BackupRecord({
    required this.id,
    required this.fileName,
    required this.createdAt,
    this.sizeBytes = 0,
    this.recordCount = 0,
    this.formatVersion = 5,
    this.checksum = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fileName': fileName,
        'createdAt': createdAt.toIso8601String(),
        'sizeBytes': sizeBytes,
        'recordCount': recordCount,
        'formatVersion': formatVersion,
        'checksum': checksum,
      };

  factory BackupRecord.fromJson(Map<String, dynamic> j) => BackupRecord(
        id: _s(j['id']),
        fileName: _s(j['fileName']),
        createdAt: _dt(j['createdAt']),
        sizeBytes: _i(j['sizeBytes']),
        recordCount: _i(j['recordCount']),
        formatVersion: _i(j['formatVersion'], 5),
        checksum: _s(j['checksum']),
      );
}
