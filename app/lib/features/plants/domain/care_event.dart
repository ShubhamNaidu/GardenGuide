import 'package:material_ui/material_ui.dart';

import '../../../core/api_enum.dart';

enum CareEventKind implements ApiEnum {
  watered('watered', 'Watered', Icons.water_drop),
  fertilized('fertilized', 'Fertilized', Icons.compost),
  pruned('pruned', 'Pruned', Icons.content_cut),
  repotted('repotted', 'Repotted', Icons.inventory_2_outlined),
  treated('treated', 'Treated pests', Icons.bug_report_outlined),
  note('note', 'Note', Icons.edit_note);

  const CareEventKind(this.apiName, this.label, this.icon);

  @override
  final String apiName;
  final String label;
  final IconData icon;
}

/// One entry in a plant's history (GET /plants/{id}/events).
class CareEvent {
  const CareEvent({
    required this.id,
    required this.plantId,
    required this.kind,
    required this.happenedAt,
    this.note,
  });

  factory CareEvent.fromJson(Map<String, dynamic> json) => CareEvent(
    id: json['id'] as int,
    plantId: json['plant_id'] as int,
    kind: fromApi(CareEventKind.values, json['kind'] as String),
    note: json['note'] as String?,
    happenedAt: DateTime.parse(json['happened_at'] as String),
  );

  final int id;
  final int plantId;
  final CareEventKind kind;
  final String? note;
  final DateTime happenedAt;
}
