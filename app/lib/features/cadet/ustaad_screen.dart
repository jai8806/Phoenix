import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../data/models/figure.dart';
import '../../data/models/ustaad.dart';
import '../../data/providers.dart';
import '../../data/unit_repository.dart';
import '../../domain/bank_answers.dart';
import '../../domain/precis_search.dart';
import '../../domain/quick_facts.dart';
import '../shared/figures.dart';
import '../shared/rich_answer.dart';

class _Message {
  const _Message(this.text,
      {required this.fromCadet,
      this.question,
      this.answer,
      this.sources = const [],
      this.isError = false,
      this.isAi = false,
      this.ai,
      this.aiPending = false,
      this.offlineNote});
  final String text;
  final bool fromCadet;

  /// The question this reply answers (for "Explain simply").
  final String? question;

  /// A checked quick fact and lines taken straight from the précis.
  final UstaadAnswer? answer;
  final List<UstaadSource> sources;
  final bool isError;
  final bool isAi;

  /// Ustaad's AI answer, written from the passages the phone found.
  final UstaadReply? ai;
  final bool aiPending;

  /// Why the précis lines are shown instead of an AI answer.
  final String? offlineNote;

  _Message withAi({UstaadReply? ai, String? offlineNote}) => _Message(text,
      fromCadet: fromCadet, question: question, answer: answer, ai: ai, offlineNote: offlineNote);
}

/// Ustaad, the study assistant. It answers from the précis saved on the phone:
/// instantly, offline and without any AI, quoting the book with chapter and
/// page. "Explain simply" asks the AI for a plainer explanation when wanted.
class UstaadScreen extends ConsumerStatefulWidget {
  const UstaadScreen({super.key});

  @override
  ConsumerState<UstaadScreen> createState() => _UstaadScreenState();
}

class _UstaadScreenState extends ConsumerState<UstaadScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _messages = <_Message>[];
  bool _thinking = false;

  static const _suggestions = [
    'What are the types of north?',
    'What is the motto of NCC?',
    'First aid for snake bite',
  ];

  static const _sampleMode =
      "I'm not connected in sample mode. Sign in with your unit account and I'll answer from your "
      'précis, showing the chapter and page each answer comes from.';

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
        }
      });

  void _send(String text) {
    final question = text.trim();
    if (question.isEmpty || _thinking) return;
    _input.clear();
    final precis = ref.read(precisProvider);
    setState(() {
      _messages.add(_Message(question, fromCadet: true));
      switch (precis.status) {
        case PrecisStatus.sample:
          _messages.add(const _Message(_sampleMode, fromCadet: false));
        case PrecisStatus.loading:
          _messages.add(const _Message(
              'Still downloading your précis for offline use. Try again in a few seconds.',
              fromCadet: false));
        case PrecisStatus.error:
          _messages.add(_Message(precis.error ?? "Couldn't load the study material.", fromCadet: false, isError: true));
        case PrecisStatus.ready:
          final senior = ref.read(authControllerProvider)?.division?.isSenior ?? true;
          final bank = ref.read(bankIndexProvider);
          final answer = askUstaad(question, precis.search!, bank: bank, preferSenior: senior);
          final passages = precis.search!.retrieve(question, preferSenior: senior);
          // Offline first: a checked fact, a strong bank answer or clearly matching
          // précis lines are answered on the phone. Only when Ustaad isn't sure
          // (and is online) does the AI check the précis, the banks and the web.
          final useAi = ref.read(isLiveProvider) && !answer.confident;
          if (useAi) {
            _messages.add(_Message('', fromCadet: false, question: question, answer: answer, aiPending: true));
            _answerWithAi(_messages.length - 1, question, passages, answer.evidence(bank.search(question, k: 3)));
          } else if (answer.found) {
            _messages.add(_Message('', fromCadet: false, question: question, answer: answer,
                offlineNote: answer.confident ? null : 'Not sure: these are the closest lines in your précis. Go online for a checked answer.'));
          } else {
            _messages.add(const _Message(
                "That isn't in your précis or the question banks. Try the words the book uses, e.g. \"types of north\" or "
                '"judging distance", or go online so Ustaad can check further.',
                fromCadet: false));
          }
      }
    });
    _toBottom();
  }

  /// Ustaad's main answer: the AI reads the passages the phone found and
  /// writes the answer. Offline or on any failure, the précis lines stay.
  Future<void> _answerWithAi(int index, String question, List<PrecisPassage> passages, List<String> evidence) async {
    final repo = ref.read(unitRepositoryProvider);
    if (repo == null) return;
    try {
      final reply = await repo.askUstaad(question, mode: 'answer', chunkIds: [for (final p in passages) p.id], facts: evidence);
      if (!mounted || index >= _messages.length) return;
      setState(() => _messages[index] = reply.covered
          ? _messages[index].withAi(ai: reply)
          : _offlineFallback(index, "Ustaad couldn't find a clear answer."));
    } catch (e) {
      if (!mounted || index >= _messages.length) return;
      setState(() => _messages[index] =
          _offlineFallback(index, e is UnitDataFailure ? e.message : "Couldn't reach Ustaad online."));
    }
    _toBottom();
  }

  /// What to show when the AI couldn't help: the closest offline lines, or a plain "not covered".
  _Message _offlineFallback(int index, String why) {
    final m = _messages[index];
    if (m.answer?.found ?? false) {
      return m.withAi(offlineNote: '$why These are the closest lines in your précis.');
    }
    return _Message("That isn't in your précis or the question banks. $why", fromCadet: false);
  }

  Future<void> _explain(String question, UstaadAnswer answer) async {
    final repo = ref.read(unitRepositoryProvider);
    if (repo == null || _thinking) return;
    setState(() => _thinking = true);
    _toBottom();
    try {
      // The AI explains what Ustaad already found, so both agree.
      final reply = await repo.askUstaad(
        question,
        chunkIds: [for (final p in answer.precis.passages) p.id],
        facts: answer.evidence([?answer.bank]),
      );
      if (!mounted) return;
      setState(() => _messages.add(_Message(reply.answer, fromCadet: false, sources: reply.sources, isAi: true)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _messages.add(_Message(
            e is UnitDataFailure ? e.message : "Couldn't explain just now. The précis lines above are still correct.",
            fromCadet: false,
            isError: true,
          )));
    } finally {
      if (mounted) setState(() => _thinking = false);
      _toBottom();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final precis = ref.watch(precisProvider);
    ref.watch(bankIndexProvider); // load the answered questions while the cadet types

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ustaad'),
        actions: [
          if (precis.status == PrecisStatus.ready)
            Padding(
              padding: const EdgeInsets.only(right: Space.lg),
              child: Tooltip(
                message: '${precis.passageCount} précis passages saved on this phone',
                child: Row(children: [
                  Icon(precis.refreshing ? Icons.sync : Icons.offline_pin_outlined, size: 18, color: c.primary),
                  const SizedBox(width: Space.xs),
                  Text('Offline ready', style: t.labelMedium?.copyWith(color: c.primary)),
                ]),
              ),
            ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(children: [
            if (precis.status == PrecisStatus.loading) const LinearProgressIndicator(),
            Expanded(
              child: _messages.isEmpty
                  ? ListView(padding: const EdgeInsets.all(Space.xl), children: [
                      const SizedBox(height: Space.xl),
                      Icon(Icons.menu_book_outlined, size: 40, color: c.primary),
                      const SizedBox(height: Space.md),
                      Text('Ask anything from your précis', style: t.titleLarge, textAlign: TextAlign.center),
                      const SizedBox(height: Space.sm),
                      Text(
                        switch (precis.status) {
                          PrecisStatus.sample => 'Sample mode: sign in with your unit account to get real answers.',
                          PrecisStatus.loading => 'Saving your précis on this phone so Ustaad works offline…',
                          PrecisStatus.error => precis.error ?? "Couldn't load the study material.",
                          PrecisStatus.ready =>
                            'Answers come straight from the book, with chapter and page. Works offline.',
                        },
                        style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                      if (precis.status == PrecisStatus.error) ...[
                        const SizedBox(height: Space.md),
                        Center(
                          child: FilledButton(
                            onPressed: () => ref.read(precisProvider.notifier).refresh(),
                            child: const Text('Try again'),
                          ),
                        ),
                      ],
                      const SizedBox(height: Space.xl),
                      for (final s in _suggestions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.sm),
                          child: OutlinedButton(onPressed: () => _send(s), child: Text(s)),
                        ),
                    ])
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(Space.lg),
                      itemCount: _messages.length + (_thinking ? 1 : 0),
                      itemBuilder: (_, i) {
                        if (i == _messages.length) return const _Thinking();
                        final m = _messages[i];
                        final a = m.answer;
                        if (a != null && m.aiPending) return const _Thinking(label: 'Ustaad is reading your précis…');
                        if (a != null && m.ai != null) {
                          final top = a.precis.passages.isEmpty ? null : a.precis.passages.first;
                          return _AiAnswer(
                            reply: m.ai!,
                            precis: a.precis.found ? a.precis : null,
                            figures: top == null
                                ? const []
                                : precis.figuresFor(top.heading.split(' · ').first, book: top.title,
                                    fromPage: top.page, toPage: top.pageEnd ?? top.page),
                            onExplain: !_thinking ? () => _explain(m.question!, a) : null,
                          );
                        }
                        if (a != null) {
                          final explain = ref.watch(isLiveProvider) && !_thinking ? () => _explain(m.question!, a) : null;
                          final top = a.precis.passages.isEmpty ? null : a.precis.passages.first;
                          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (m.offlineNote != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: Space.xs),
                                child: Text(m.offlineNote!, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
                              ),
                            if (a.fact != null) _FactBubble(fact: a.fact!, onExplain: a.precis.found ? null : explain),
                            if (a.bank != null) _BankBubble(match: a.bank!),
                            if (top != null && a.precis.found)
                              _PrecisBubble(
                                answer: a.precis,
                                compact: a.fact != null || a.bank != null,
                                figures: precis.figuresFor(top.heading.split(' · ').first, book: top.title,
                                    fromPage: top.page, toPage: top.pageEnd ?? top.page),
                                onExplain: explain,
                              ),
                          ]);
                        }
                        return _Bubble(m);
                      },
                    ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.md),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      textInputAction: TextInputAction.send,
                      onSubmitted: _send,
                      maxLength: 500,
                      decoration: const InputDecoration(labelText: 'Ask a question', counterText: ''),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  IconButton.filled(
                    tooltip: 'Send',
                    onPressed: () => _send(_input.text),
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Lines quoted from the précis, the full passage on demand, and "Explain simply".
class _PrecisBubble extends StatefulWidget {
  const _PrecisBubble({required this.answer, required this.onExplain, this.figures = const [], this.compact = false});

  final PrecisAnswer answer;

  /// Shown under a quick fact: titled "Also in your précis".
  final bool compact;
  final List<PrecisFigure> figures;
  final VoidCallback? onExplain;

  @override
  State<_PrecisBubble> createState() => _PrecisBubbleState();
}

class _PrecisBubbleState extends State<_PrecisBubble> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final top = widget.answer.passages.first;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: Space.sm),
        padding: const EdgeInsets.all(Space.lg),
        constraints: const BoxConstraints(maxWidth: 600),
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border(left: BorderSide(color: c.primary, width: 3)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.menu_book_outlined, size: 16, color: c.primary),
            const SizedBox(width: Space.xs),
            Text(widget.compact ? 'ALSO IN YOUR PRÉCIS' : 'FROM YOUR PRÉCIS',
                style: t.labelSmall?.copyWith(color: c.primary, letterSpacing: 1.1)),
          ]),
          const SizedBox(height: Space.sm),
          for (final s in widget.answer.snippets) ...[
            RichAnswer(s.text, style: t.bodyMedium),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: Space.sm),
              child: Text(s.passage.citation, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            ),
          ],
          if (widget.figures.isNotEmpty) ...[
            const SizedBox(height: Space.xs),
            FigureStrip(figures: widget.figures.take(4).toList(), height: 96),
            const SizedBox(height: Space.sm),
          ],
          if (_expanded) ...[
            const Divider(),
            const SizedBox(height: Space.sm),
            Text(top.heading, style: t.labelLarge),
            const SizedBox(height: Space.xs),
            SelectableText(top.content, style: t.bodyMedium),
            const SizedBox(height: Space.xs),
            Text(top.citation, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
          ],
          Wrap(spacing: Space.sm, children: [
            TextButton.icon(
              onPressed: () => setState(() => _expanded = !_expanded),
              icon: Icon(_expanded ? Icons.expand_less : Icons.article_outlined, size: 18),
              label: Text(_expanded ? 'Hide passage' : 'Read full passage'),
            ),
            if (widget.onExplain != null)
              TextButton.icon(
                onPressed: widget.onExplain,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: const Text('Explain simply'),
              ),
          ]),
        ]),
      ),
    );
  }
}

/// A short checked answer, for facts the précis lacks or that change.
class _FactBubble extends StatelessWidget {
  const _FactBubble({required this.fact, this.onExplain});

  final QuickFact fact;
  final VoidCallback? onExplain;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: Space.sm),
        padding: const EdgeInsets.all(Space.lg),
        constraints: const BoxConstraints(maxWidth: 600),
        decoration: BoxDecoration(
          color: c.primaryContainer.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border(left: BorderSide(color: c.tertiary, width: 3)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: Space.xs, runSpacing: 2, children: [
            Icon(Icons.verified_outlined, size: 16, color: c.tertiary),
            Text('QUICK FACT', style: t.labelSmall?.copyWith(color: c.tertiary, letterSpacing: 1.1)),
            if (fact.checked != null)
              Text('· checked ${fact.checked}', style: t.labelSmall?.copyWith(color: c.onSurfaceVariant)),
          ]),
          const SizedBox(height: Space.sm),
          RichAnswer(fact.answer, style: t.bodyMedium),
          const SizedBox(height: Space.sm),
          Text(fact.source, style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
          if (onExplain != null)
            TextButton.icon(
              onPressed: onExplain,
              icon: const Icon(Icons.auto_awesome, size: 18),
              label: const Text('Explain simply'),
            ),
        ]),
      ),
    );
  }
}

/// A bank or past-paper question asking the same thing, with its answer.
class _BankBubble extends StatelessWidget {
  const _BankBubble({required this.match});
  final BankMatch match;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final q = match.question;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: Space.sm),
        padding: const EdgeInsets.all(Space.lg),
        constraints: const BoxConstraints(maxWidth: 600),
        decoration: BoxDecoration(
          color: c.secondaryContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border(left: BorderSide(color: c.secondary, width: 3)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.fact_check_outlined, size: 16, color: c.secondary),
            const SizedBox(width: Space.xs),
            Expanded(
              child: Text('FROM PAST PAPERS & QUESTION BANKS',
                  style: t.labelSmall?.copyWith(color: c.secondary, letterSpacing: 1.1)),
            ),
          ]),
          const SizedBox(height: Space.sm),
          Text(match.answer, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: Space.xs),
          Text('Q: ${q.prompt}', style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant)),
          const SizedBox(height: Space.xs),
          Text(
            [q.subject, if (!q.checked) 'answer set by AI, not yet checked by a senior'].join(' · '),
            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ]),
      ),
    );
  }
}

/// Ustaad's answer, written by the AI from the précis, with its sources, the
/// précis lines it used on demand, and "Explain simply".
class _AiAnswer extends StatefulWidget {
  const _AiAnswer({required this.reply, this.precis, this.figures = const [], this.onExplain});

  final UstaadReply reply;
  final PrecisAnswer? precis;
  final List<PrecisFigure> figures;
  final VoidCallback? onExplain;

  @override
  State<_AiAnswer> createState() => _AiAnswerState();
}

class _AiAnswerState extends State<_AiAnswer> {
  bool _showLines = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final r = widget.reply;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: Space.sm),
        padding: const EdgeInsets.all(Space.lg),
        constraints: const BoxConstraints(maxWidth: 600),
        decoration: BoxDecoration(
          color: c.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border(left: BorderSide(color: r.general ? context.status.warning : c.primary, width: 3)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: Space.xs, children: [
            Icon(r.general ? Icons.info_outline : Icons.menu_book_outlined, size: 16, color: r.general ? context.status.warning : c.primary),
            Text(r.general ? 'CHECKED ONLINE' : 'USTAAD · FROM YOUR PRÉCIS',
                style: t.labelSmall?.copyWith(color: r.general ? context.status.warning : c.primary, letterSpacing: 1.1)),
          ]),
          if (r.general)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('Verified with current sources, not only the précis. For the exam, go with what the précis says if a "Précis says" line is shown.',
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
            ),
          const SizedBox(height: Space.sm),
          RichAnswer(r.answer, style: t.bodyMedium),
          if (widget.figures.isNotEmpty && !r.general) ...[
            const SizedBox(height: Space.md),
            FigureStrip(figures: widget.figures.take(4).toList(), height: 96),
          ],
          if (r.sources.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Text('SOURCES', style: t.labelSmall?.copyWith(color: c.onSurfaceVariant, letterSpacing: 1.1)),
            const SizedBox(height: 2),
            for (final s in r.sources)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('${s.n}  ${s.label}', style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
              ),
          ],
          if (_showLines && widget.precis != null) ...[
            const Divider(height: Space.xl),
            for (final s in widget.precis!.snippets) ...[
              RichAnswer(s.text, style: t.bodySmall),
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: Space.sm),
                child: Text(s.passage.citation, style: t.labelSmall?.copyWith(color: c.onSurfaceVariant)),
              ),
            ],
          ],
          Wrap(spacing: Space.sm, children: [
            if (widget.precis != null)
              TextButton.icon(
                onPressed: () => setState(() => _showLines = !_showLines),
                icon: Icon(_showLines ? Icons.expand_less : Icons.format_quote_outlined, size: 18),
                label: Text(_showLines ? 'Hide the précis lines' : 'Show the précis lines'),
              ),
            if (widget.onExplain != null)
              TextButton.icon(
                onPressed: widget.onExplain,
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: const Text('Explain simply'),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _Thinking extends StatelessWidget {
  const _Thinking({this.label = 'Writing a simpler explanation…'});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: Space.sm),
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
        decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(Radii.lg)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: Space.sm),
          Flexible(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.message);

  final _Message message;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final mine = message.fromCadet;
    final fg = mine ? c.onPrimary : (message.isError ? c.onErrorContainer : c.onSurface);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: Space.sm),
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
        constraints: const BoxConstraints(maxWidth: 560),
        decoration: BoxDecoration(
          color: mine ? c.primary : (message.isError ? c.errorContainer : c.surfaceContainerHigh),
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (message.isAi) ...[
            Row(children: [
              Icon(Icons.auto_awesome, size: 14, color: c.onSurfaceVariant),
              const SizedBox(width: Space.xs),
              Text('AI EXPLANATION', style: t.labelSmall?.copyWith(color: c.onSurfaceVariant, letterSpacing: 1.1)),
            ]),
            const SizedBox(height: Space.xs),
          ],
          if (message.isAi)
            RichAnswer(message.text, style: t.bodyMedium?.copyWith(color: fg))
          else
            SelectableText(message.text, style: t.bodyMedium?.copyWith(color: fg)),
          if (message.sources.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            Text('SOURCES', style: t.labelSmall?.copyWith(color: c.onSurfaceVariant, letterSpacing: 1.1)),
            const SizedBox(height: Space.xs),
            for (final s in message.sources)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('[${s.n}] ${s.label}', style: t.bodySmall?.copyWith(color: c.onSurfaceVariant)),
              ),
          ],
        ]),
      ),
    );
  }
}
