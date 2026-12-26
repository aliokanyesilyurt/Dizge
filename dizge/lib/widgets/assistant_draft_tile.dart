import 'package:flutter/material.dart';

import '../core/proposals.dart' show kProposalOpacity;
import '../models/task.dart';
import '../theme.dart';
import 'proposal_sheets.dart' show DashedBorder;

/// Asistan taslağının haftadaki hayaleti: saydam, kesik kenarlı, sürüklenmez.
/// Çakışıyorsa kenarı kırmızı. Dokununca taslak listesi açılır.
class AssistantDraftTile extends StatelessWidget {
  const AssistantDraftTile({
    super.key,
    required this.task,
    required this.clashes,
    this.onTap,
  });

  final Task task;
  final bool clashes;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Taslak: ${task.title}${clashes ? ', çakışıyor' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Opacity(
          // Çakışan taslak geri çekilmesin: karar bekleyen o.
          opacity: clashes ? 1 : kProposalOpacity,
          child: CustomPaint(
            foregroundPainter: DashedBorder(
              color: clashes ? c.danger : task.color,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: task.color.withValues(alpha: 0.18),
                borderRadius: R.radiusXs,
              ),
              padding: const EdgeInsets.fromLTRB(S.xs, S.hair, S.hair, 0),
              alignment: Alignment.topLeft,
              child: ExcludeSemantics(
                child: Text(
                  task.title,
                  overflow: TextOverflow.fade,
                  style: TextStyle(color: c.ink, fontSize: T.micro),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
