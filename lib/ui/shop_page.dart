import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/rewards.dart';
import '../core/tree.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'tree_painter.dart';
import 'widgets.dart';

Future<void> openShop(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => const ShopPage()));

/// Kredilerin harcandığı yer: büyüyen ağacın ve kendi ödüllerin.
class ShopPage extends StatelessWidget {
  const ShopPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 2,
      // Mesajlar bu sayfanın üstünde görünsün diye kendi messenger'ı.
      child: ScaffoldMessenger(
        child: Scaffold(
          appBar: AppBar(
            title: Text(S.shopTitle),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Chip(
                  avatar:
                      Icon(Icons.eco, size: 18, color: theme.colorScheme.primary),
                  label: Text(S.creditsChip(s.balance)),
                ),
              ),
            ],
            bottom: TabBar(tabs: [
              Tab(text: S.treeTab),
              Tab(text: S.rewardsTab),
            ]),
          ),
          body: const SafeArea(
              top: false,
              child: TabBarView(children: [_TreeTab(), _Rewards()])),
        ),
      ),
    );
  }
}

void _say(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text)));
}

// ---------- ağaç ----------

const _sky = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF17364A), Color(0xFF2E5A50)],
  ),
  borderRadius: BorderRadius.all(Radius.circular(24)),
);

class _TreeTab extends StatelessWidget {
  const _TreeTab();

  Future<void> _plant(BuildContext context) async {
    if (await context.read<AppState>().plantTree()) {
      HapticFeedback.mediumImpact();
    }
  }

  Future<void> _advance(BuildContext context, Tree tree) async {
    final s = context.read<AppState>();
    final name = tree.label;
    if (!await s.advanceTree()) return;
    HapticFeedback.mediumImpact();
    if (tree.isLastStage && context.mounted) {
      _say(context, S.treeAddedMsg(name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    final tree = s.tree;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Stack(
          children: [
            Container(
          decoration: _sky,
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
          child: Column(
            children: [
              if (tree != null) ...[
                Text(tree.label, style: theme.textTheme.titleLarge),
                Text(S.treeStage(tree.stage),
                    style: theme.textTheme.bodySmall),
              ],
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 300),
                  child: AspectRatio(
                    aspectRatio: 1,
                    // Aşama atlayınca ağaç yumuşakça büyür.
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(tree?.id),
                      tween: Tween(end: tree?.growth ?? 0),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, growth, _) => CustomPaint(
                        painter: tree == null
                            ? const TreePainter(
                                kind: TreeKind.oak,
                                seed: 0,
                                growth: 0,
                                planted: false)
                            : TreePainter(
                                kind: tree.kind,
                                seed: tree.seed,
                                growth: growth,
                                golden: tree.golden && tree.revealed,
                                faded: s.treeThirsty),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                icon: const Icon(Icons.info_outline),
                tooltip: S.treeInfo,
                onPressed: () => _showTreeInfo(context, tree),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (tree == null) ...[
          Text(S.noTree, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: s.balance >= seedCost ? () => _plant(context) : null,
            icon: const Icon(Icons.eco),
            label: Text(S.plantSeed(seedCost)),
          ),
        ] else ...[
          Row(
            children: [
              for (var i = 1; i <= stageCount; i++) ...[
                if (i > 1) const SizedBox(width: 4),
                Expanded(
                  child: LinearProgressIndicator(
                    value: i < tree.stage
                        ? 1
                        : i == tree.stage
                            ? (tree.minutes / tree.neededMinutes)
                                .clamp(0.0, 1.0)
                            : 0,
                    minHeight: 10,
                    borderRadius: BorderRadius.circular(6),
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Text(
              S.treeWorked(
                  min(tree.minutes, tree.neededMinutes), tree.neededMinutes),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
              tree.ready
                  ? S.treeReady
                  : S.treeNeeds(tree.neededMinutes - tree.minutes),
              textAlign: TextAlign.center),
          if (s.treeThirsty) ...[
            const SizedBox(height: 4),
            Text(S.treeThirsty,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 12),
          if (tree.ready)
            FilledButton.icon(
              onPressed: tree.isLastStage || s.balance >= tree.nextCost!
                  ? () => _advance(context, tree)
                  : null,
              icon: Icon(tree.isLastStage ? Icons.park : Icons.eco),
              label: Text(tree.isLastStage
                  ? S.addToForest
                  : S.growTree(tree.nextCost!)),
            )
          else if (!tree.isLastStage)
            Text(
                S.nextNeeds(tree.nextCost!, tree.nextMinutes!),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 28, 4, 8),
          child: Text(S.forestTitle(s.forest.length),
              style: theme.textTheme.titleSmall
                  ?.copyWith(color: theme.colorScheme.primary)),
        ),
        if (s.forest.isEmpty)
          Padding(
            padding: const EdgeInsets.all(4),
            child: Text(S.forestEmpty, style: theme.textTheme.bodySmall),
          )
        else
          GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final t in s.forest) _ForestTile(tree: t),
            ],
          ),
      ],
    );
  }
}

/// Her türün aşama başına kredi ve süresi; [current] listenin başında durur.
void _showTreeInfo(BuildContext context, Tree? current) {
  Widget section(BuildContext ctx, String title, TreeKind kind,
      {int stage = 0}) {
    final theme = Theme.of(ctx);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title,
              style: theme.textTheme.titleSmall
                  ?.copyWith(color: theme.colorScheme.primary)),
          Text(S.treeTotal(kind.totalCost, kind.totalHours),
              style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          for (var i = 0; i < stageCount; i++)
            Text(
              S.treeInfoRow(i + 1, kind.stages[i].$1, kind.stages[i].$2),
              style: i + 1 == stage
                  ? const TextStyle(fontWeight: FontWeight.bold)
                  : null,
            ),
        ],
      ),
    );
  }

  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(S.treeInfo),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (current != null)
              section(ctx, S.growingNow(current.label), current.kind,
                  stage: current.stage),
            for (final k in TreeKind.values)
              if (current == null || !current.revealed || current.kind != k)
                section(ctx, k.label, k),
          ],
        ),
      ),
      actions: [
        FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(S.ok)),
      ],
    ),
  );
}

class _ForestTile extends StatelessWidget {
  const _ForestTile({required this.tree});
  final Tree tree;

  void _show(BuildContext context) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tree.label),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 240,
                height: 240,
                decoration: _sky,
                child: CustomPaint(painter: TreePainter.of(tree)),
              ),
              const SizedBox(height: 12),
              Text(
                  S.treeDates(formatDayLong(tree.plantedDate),
                      formatDayLong(tree.finishedDate!)),
                  textAlign: TextAlign.center),
            ],
          ),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(ctx), child: Text(S.ok)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => _show(context),
        child: Ink(
          decoration: _sky,
          child: CustomPaint(painter: TreePainter.of(tree)),
        ),
      );
}

// ---------- ödüller ----------

class _Rewards extends StatelessWidget {
  const _Rewards();

  Future<void> _edit(BuildContext context, [Reward? reward]) async {
    final s = context.read<AppState>();
    final result = await showDialog<Reward>(
      context: context,
      builder: (_) => _RewardDialog(reward: reward),
    );
    if (result != null) await s.saveReward(result);
  }

  Future<void> _buy(BuildContext context, Reward r) async {
    final s = context.read<AppState>();
    final sure = await confirmDialog(context,
        title: r.title,
        message: S.buyRewardConfirm(r.price),
        confirm: S.buy);
    if (!sure || !context.mounted) return;
    if (await s.buyReward(r) && context.mounted) {
      HapticFeedback.heavyImpact();
      _say(context, S.rewardBought(r.title));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
      children: [
        if (s.rewards.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 24, 32, 16),
            child: Text(S.rewardsEmpty, textAlign: TextAlign.center),
          ),
        for (final r in s.rewards)
          Dismissible(
            key: ValueKey('reward-${r.id}'),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 24),
              color: theme.colorScheme.errorContainer,
              child: Icon(Icons.delete_outline,
                  color: theme.colorScheme.onErrorContainer),
            ),
            confirmDismiss: (_) => confirmDialog(context,
                title: S.delete, message: S.deleteRewardConfirm(r.title)),
            onDismissed: (_) => s.deleteReward(r),
            child: Card(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: ListTile(
                title: Text(r.title),
                subtitle: s.balance >= r.price
                    ? Text(S.creditsChip(r.price.toDouble()))
                    : Text(S.rewardMissing(r.price, r.price - s.balance)),
                onTap: () => _edit(context, r),
                trailing: FilledButton(
                  onPressed:
                      s.balance >= r.price ? () => _buy(context, r) : null,
                  child: Text(S.buy),
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: OutlinedButton.icon(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
            label: Text(S.addReward),
          ),
        ),
        if (s.purchases.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
            child: Text(S.purchaseHistory,
                style: theme.textTheme.titleSmall
                    ?.copyWith(color: theme.colorScheme.primary)),
          ),
          for (final p in s.purchases)
            ListTile(
              dense: true,
              title: Text(p.title),
              subtitle: Text(
                  '${formatDayShort(p.date)} · ${S.creditsChip(p.price)}'),
              trailing: p.date != s.today
                  ? null
                  : TextButton(
                      onPressed: () => s.undoPurchase(p),
                      child: Text(S.undo),
                    ),
            ),
        ],
      ],
    );
  }
}

class _RewardDialog extends StatefulWidget {
  const _RewardDialog({this.reward});
  final Reward? reward;

  @override
  State<_RewardDialog> createState() => _RewardDialogState();
}

class _RewardDialogState extends State<_RewardDialog> {
  late final _title = TextEditingController(text: widget.reward?.title ?? '');
  late final _price =
      TextEditingController(text: '${widget.reward?.price ?? 50}');

  @override
  void dispose() {
    _title.dispose();
    _price.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _title.text.trim();
    final price = int.tryParse(_price.text) ?? 0;
    if (title.isEmpty || price <= 0) return;
    Navigator.pop(
        context, Reward(id: widget.reward?.id, title: title, price: price));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.reward == null ? S.addReward : S.editReward),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                  labelText: S.rewardName, hintText: S.rewardNameHint),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(5),
              ],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(labelText: S.rewardPrice),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: Text(S.cancel)),
          FilledButton(onPressed: _submit, child: Text(S.save)),
        ],
      );
}
