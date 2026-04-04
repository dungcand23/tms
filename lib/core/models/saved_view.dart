class SavedView {
  final String id;
  final String module;
  final String name;
  final bool isDefault;
  final String createdAtIso;
  final Map<String, dynamic> payload;

  const SavedView({
    required this.id,
    required this.module,
    required this.name,
    required this.isDefault,
    required this.createdAtIso,
    required this.payload,
  });

  factory SavedView.fromJson(Map<String, dynamic> json) => SavedView(
        id: (json['id'] ?? '') as String,
        module: (json['module'] ?? '') as String,
        name: (json['name'] ?? '') as String,
        isDefault: (json['isDefault'] ?? false) as bool,
        createdAtIso: (json['createdAtIso'] ?? '') as String,
        payload: (json['payload'] as Map?)?.cast<String, dynamic>() ?? const {},
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'module': module,
        'name': name,
        'isDefault': isDefault,
        'createdAtIso': createdAtIso,
        'payload': payload,
      };
}
