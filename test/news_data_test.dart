// 오늘의 헬스 소식 (F-HOME-10) — data/news.csv 검사·생성, 날짜별 기사, 기사 전체 보기
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:fit_link/data/news.dart';
import 'package:fit_link/screens/home/news_section.dart';
import 'package:fit_link/state/app_state.dart';

import '../tool/data/news_csv.dart';

void main() {
  final csv = File('data/$newsFile').readAsStringSync();

  test('data/news.csv 에 오류가 없고, lib/data/news_data.dart 가 CSV와 일치한다', () {
    final r = importNews(csv);
    expect(r.errors, isEmpty);
    final code = File('lib/data/news_data.dart').readAsStringSync().replaceAll('\r\n', '\n');
    expect(code, generateNews(r.rows!), reason: 'CSV를 고친 뒤 dart run tool/data/import_news.dart 를 실행하세요');
    expect(newsItems.length, r.rows!.length);
    expect(newsItems.length, greaterThanOrEqualTo(7)); // 일주일 동안 겹치지 않게
  });

  test('잘못된 행은 행 번호와 함께 알려 준다', () {
    const head = '기사ID,분류,아이콘,제목,요약,본문,참고 자료,관심 운동\n';
    final r = importNews('${head}news-1,속보,,제목,요약,본문,\nnews-02,영양,🥩,,요약,"여러 줄\n본문",\nnews-02,영양,🥩,제목,요약,본문,\n');
    expect(r.rows, isNull);
    expect(r.errors, containsAll([
      contains('2행: 기사ID "news-1"'),
      contains('2행: 분류 "속보"'),
      contains('2행: 아이콘'),
      contains('3행: 제목이(가) 비어'),
      contains('5행: 기사ID "news-02"가 앞에서 이미'), // 여러 줄 칸 때문에 엑셀 행 번호는 5
    ]));
    expect(importNews('기사ID,분류\n').errors.single, contains('머리글'));
  });

  test('관심 운동 칸은 웨이트·홈트·유산소만 (비우면 모두)', () {
    const head = '기사ID,분류,아이콘,제목,요약,본문,참고 자료,관심 운동\n';
    final ok = importNews('${head}news-01,영양,🥩,제목,요약,본문,,유산소·홈트\nnews-02,영양,🥩,제목,요약,본문,,\n');
    expect([for (final r in ok.rows!) r.interests], [[2, 1], <int>[]]);
    expect(importNews('${head}news-01,영양,🥩,제목,요약,본문,,요가\n').errors.single, contains('관심 운동 "요가"'));
  });

  test('날짜마다 차례로 돌고, 지난 3일은 그 날의 기사', () {
    final a = newsFor(DateTime(2026, 12, 8, 23));
    final b = newsFor(DateTime(2026, 12, 9, 1));
    expect(a.today, isNot(same(b.today)));
    expect(b.past.first.item, same(a.today));
    expect(b.past.first.day, DateTime(2026, 12, 8));
    expect(a.past.length, 3);
    final week = {for (var d = 1; d <= 7; d++) newsFor(DateTime(2026, 12, d)).today.id};
    expect(week.length, 7);
  });

  testWidgets('기사를 누르면 본문·참고 자료·안내를 보여 준다', (t) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final s = AppState.I..now = () => DateTime(2026, 12, 8, 9);
    addTearDown(() => s.now = DateTime.now);
    t.view.physicalSize = const Size(430 * 3, 2400 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: NewsSection()))));
    final n = newsFor(s.now());
    expect(find.text(n.today.title), findsOneWidget);
    expect(find.text(n.today.summary), findsOneWidget);
    await t.tap(find.text('자세히 보기 ›'));
    await t.pump(const Duration(seconds: 1)); // LiveDot이 계속 움직여 pumpAndSettle은 끝나지 않음
    expect(find.text(n.today.body.split('\n\n').first), findsOneWidget);
    if (n.today.source.isNotEmpty) expect(find.text('참고: ${n.today.source}'), findsOneWidget);
    expect(find.textContaining('의사·전문가와 상의'), findsOneWidget);
    await t.tapAt(const Offset(20, 20)); // 시트 바깥을 눌러 닫기
    await t.pump(const Duration(seconds: 1)); // LiveDot이 계속 움직여 pumpAndSettle은 끝나지 않음
    await t.tap(find.text(n.past.first.item.title));
    await t.pump(const Duration(seconds: 1)); // LiveDot이 계속 움직여 pumpAndSettle은 끝나지 않음
    expect(find.text(n.past.first.item.body.split('\n\n').first), findsOneWidget);
  });
}
