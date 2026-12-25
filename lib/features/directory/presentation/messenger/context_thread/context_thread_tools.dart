// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../../core/ui/board/board_tools.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../domain/messenger.dart';

/// What a conversation offers beside its messages: an inquiry is closed in view, a group shows who is in it and a
/// person is blocked from the menu. [openGroup] and [block] are null where there is no group or nobody to block;
/// nothing is offered on a conversation that does not exist yet, except blocking the person.
List<BoardTool> contextThreadTools(
  AppLocalizations l10n, {
  required MessageContextKind kind,
  required bool exists,
  required VoidCallback close,
  required VoidCallback? openGroup,
  required VoidCallback? block,
}) => [
  if (kind.isInquiry && exists)
    BoardTool.keyed(
      key: const ValueKey('inquiry-close'),
      icon: Icons.task_alt,
      label: l10n.messengerInquiryClose,
      onPressed: close,
      place: BoardToolPlace.beside,
    ),
  if (openGroup != null)
    BoardTool.keyed(
      key: const ValueKey('agroup-info'),
      icon: Icons.groups_outlined,
      label: l10n.taxRefGroup,
      onPressed: openGroup,
    ),
  if (block != null)
    BoardTool.keyed(
      key: const ValueKey('account-block'),
      icon: Icons.block_outlined,
      label: l10n.blockPersonAction,
      onPressed: block,
    ),
];
