class MatterRecord {
  final String id;
  final String matterId;
  final String type; // note, task, advice, document_request, timeline
  final String title;
  final String? description;
  final DateTime createdAt;
  final String createdBy;

  MatterRecord({
    required this.id,
    required this.matterId,
    required this.type,
    required this.title,
    this.description,
    required this.createdAt,
    required this.createdBy,
  });

  factory MatterRecord.fromJson(Map<String, dynamic> json) {
    // The backend models a record as kind/body while this app speaks
    // type/description, and rows stored under either spelling are still read.
    // Both names therefore feed the same two fields.
    final rawType = json['type'] ?? json['kind'];
    final type = rawType?.toString() ?? '';
    final rawDescription = json['description'] ?? json['body'];
    final description = rawDescription?.toString() ?? '';

    return MatterRecord(
      id: json['id']?.toString() ?? '',
      matterId: json['matterId'] ?? '',
      type: type.isEmpty ? 'note' : type,
      title: json['title'] ?? '',
      description: description.isEmpty ? null : description,
      createdAt: json['createdAt'] is int
          ? DateTime.fromMillisecondsSinceEpoch(json['createdAt'] as int)
          : (DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now()),
      createdBy: json['createdBy'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'matterId': matterId,
      'type': type,
      'title': title,
      'description': description,
      'createdAt': createdAt.toIso8601String(),
      'createdBy': createdBy,
    };
  }
}
