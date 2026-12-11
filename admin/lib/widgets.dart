// 화면들이 함께 쓰는 작은 부품
import 'package:flutter/material.dart';

import 'api.dart';

/// 불러오기 → 내용 / 오류 + 다시 시도
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, VoidCallback reload) builder;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> _future = widget.load();

  void _reload() => setState(() {
    _future = widget.load();
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _future,
    builder: (context, snap) {
      if (snap.hasError) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${snap.error}', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _reload, child: const Text('다시 시도')),
            ],
          ),
        );
      }
      if (!snap.hasData) return const Center(child: CircularProgressIndicator());
      return widget.builder(context, snap.data as T, _reload);
    },
  );
}

/// 화면 제목 + 오른쪽 버튼들
class PageHeader extends StatelessWidget {
  const PageHeader(this.title, {super.key, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
                ),
            ],
          ),
        ),
        ...actions.map((a) => Padding(padding: const EdgeInsets.only(left: 8), child: a)),
      ],
    ),
  );
}

void toast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(msg)));

/// 작업 실행 → 성공 문구 또는 오류 문구
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (context.mounted && done != null) toast(context, done);
    return true;
  } on ApiException catch (e) {
    if (context.mounted) toast(context, e.message);
    return false;
  }
}

/// 사유 입력 (지우기·정리 등) — 취소하면 null
Future<String?> askReason(BuildContext context, {required String title, String? warning, String action = '확인'}) async {
  final c = TextEditingController();
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => Disposer(
      [c],
      child: AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (warning != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(warning, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ),
              TextField(
                controller: c,
                autofocus: true,
                maxLength: 200,
                decoration: const InputDecoration(labelText: '사유 (감사 기록에 남아요)', border: OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(
            onPressed: () {
              if (c.text.trim().length >= 2) Navigator.pop(ctx, c.text.trim());
            },
            child: Text(action),
          ),
        ],
      ),
    ),
  );
  return r;
}

/// 날짜·시각 (한국 시간 표시)
String when(String? iso) {
  if (iso == null) return '—';
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return iso;
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// 입력 칸 한 줄
class Field extends StatelessWidget {
  const Field(this.controller, this.label, {super.key, this.hint, this.enabled = true, this.number = false, this.lines = 1, this.obscure = false});
  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool enabled, number, obscure;
  final int lines;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      minLines: lines,
      maxLines: obscure ? 1 : lines,
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true, signed: true) : null,
      decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), isDense: true),
    ),
  );
}

/// 대화상자 안 입력 칸의 컨트롤러를 대화상자가 완전히 닫힌 뒤(닫힘 애니메이션 후) 정리한다.
/// showDialog가 끝난 직후 바로 dispose하면 닫히는 동안 다시 그려질 때 오류가 난다.
class Disposer extends StatefulWidget {
  const Disposer(this.controllers, {super.key, required this.child});
  final List<ChangeNotifier> controllers;
  final Widget child;

  @override
  State<Disposer> createState() => _DisposerState();
}

class _DisposerState extends State<Disposer> {
  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
