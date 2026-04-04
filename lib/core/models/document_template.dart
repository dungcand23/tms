import 'document.dart';

class DocumentTemplate {
  final String id;
  final String name;
  final String docType;
  final String? note;
  final String createdAtIso;
  final String createdBy;
  final List<DocumentLine> lines;

  const DocumentTemplate({
    required this.id,
    required this.name,
    required this.docType,
    required this.note,
    required this.createdAtIso,
    required this.createdBy,
    required this.lines,
  });

  factory DocumentTemplate.fromJson(Map<String, dynamic> json) => DocumentTemplate(
        id: (json['id'] ?? '') as String,
        name: (json['name'] ?? '') as String,
        docType: (json['docType'] ?? '') as String,
        note: json['note'] as String?,
        createdAtIso: (json['createdAtIso'] ?? '') as String,
        createdBy: (json['createdBy'] ?? '') as String,
        lines: (json['lines'] as List?)
                ?.map((e) => DocumentLine.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const <DocumentLine>[],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'docType': docType,
        'note': note,
        'createdAtIso': createdAtIso,
        'createdBy': createdBy,
        'lines': lines.map((e) => e.toJson()).toList(),
      };
}
