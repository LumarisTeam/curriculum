// 解析与索引热路径的微基准。
//
// 运行（建议 AOT，结果更接近发布版 App）：
//
//     dart compile exe benchmark/curriculum_benchmark.dart -o /tmp/curriculum_bench
//     /tmp/curriculum_bench
//
// 必须在包根目录运行：基准直接读取 test/fixtures 下的真实样本。
// ignore_for_file: avoid_print

import 'dart:convert';
import 'dart:io';

import 'package:curriculum/curriculum.dart';
import 'package:curriculum/warehouse.dart';

/// 防止编译器把无副作用的调用优化掉。
int _sink = 0;

void main() {
  final indexBytes = File('test/fixtures/warehouse/school_index.pb').readAsBytesSync();
  final catalog = WarehouseCatalog.fromPbBytes(indexBytes);
  final registry = WarehouseRegistry(catalog);
  final adapterIds = <String>[
    for (final school in catalog.schools)
      for (final adapter in school.adapters) adapter.adapterId,
  ];

  final standard = File('test/fixtures/standard_grid/basic.html').readAsStringSync();
  final xauat = File('test/fixtures/xauat/basic.html').readAsStringSync();
  final large = _largeGrid();
  final largeDocument = parseHtmlDocument(large);
  final coursesJson = jsonEncode(<Map<String, dynamic>>[
    for (var i = 0; i < 200; i++)
      <String, dynamic>{
        'name': '课程$i',
        'teacher': '教师$i',
        'position': '教$i',
        'day': i % 7 + 1,
        'startSection': 1,
        'endSection': 2,
        'weeks': <int>[for (var w = 1; w <= 18; w++) w],
      },
  ]);

  _measure('catalog: decode school_index.pb', () {
    return WarehouseCatalog.fromPbBytes(indexBytes).schools.length;
  });
  _measure('catalog: adapterById × all', () {
    var hits = 0;
    for (final id in adapterIds) {
      if (catalog.adapterById(id) != null) hits++;
    }
    return hits;
  });
  _measure('registry: visibleSchools', () => registry.visibleSchools.length);
  _measure('registry: search("大学")', () => registry.search('大学').length);
  _measure('registry: search("xauat")', () => registry.search('xauat').length);

  _measure('parse: parseWeeks', () => parseWeeks('1-8周(单),９－16周（双）')!.weeks.length);
  _measure('parse: parseSections', () => parseSections('星期三第3-4节')!.length);

  _measure('html: parseAuto standard_grid', () {
    return SchoolAdapterRegistry.standard.parseAuto(standard).courses.length;
  });
  _measure('html: parseAuto xauat', () {
    return SchoolAdapterRegistry.standard.parseAuto(xauat).courses.length;
  });
  _measure('html: parseAuto large grid', () {
    return SchoolAdapterRegistry.standard.parseAuto(large).courses.length;
  });
  _measure('html: large grid (DOM ready)', () {
    return const StandardGridAdapter().parseDocument(largeDocument).courses.length;
  });
  _measure('import: decode 200 courses', () => decodeImportedCourses(coursesJson).length);

  if (_sink == 0) print('unexpected empty results');
}

/// 12 节 × 7 天、每格 3 条记录的满课表，模拟大体量页面。
String _largeGrid() {
  const days = '一二三四五六日';
  final b = StringBuffer('<html><body><table id="kbTable"><tr><th>节次</th>')
    ..write('<th colspan="7">星期</th></tr><tr><th></th>');
  for (final day in days.split('')) {
    b.write('<th>星期$day</th>');
  }
  b.write('</tr>');
  for (var section = 1; section <= 12; section++) {
    b.write('<tr><th>第$section节</th>');
    for (var day = 1; day <= 7; day++) {
      b.write('<td>');
      for (var i = 0; i < 3; i++) {
        b.write(
          '<div>课程$section$day$i</div><div>张三</div>'
          '<div>${i * 5 + 1}-${i * 5 + 5}周</div><div>教学楼$section$day$i</div>',
        );
      }
      b.write('</td>');
    }
    b.write('</tr>');
  }
  b.write('</table></body></html>');
  return b.toString();
}

/// 预热后取 40 个短轮次里最快的一轮，单位 µs/次。
///
/// 取最小值而非均值：机器繁忙时短轮次更可能避开抢占，结果更稳定。
void _measure(String label, int Function() body) {
  _runFor(const Duration(milliseconds: 200), body);
  var best = double.infinity;
  for (var i = 0; i < 40; i++) {
    final perCall = _runFor(const Duration(milliseconds: 30), body);
    if (perCall < best) best = perCall;
  }
  print('${label.padRight(36)}${best.toStringAsFixed(2).padLeft(12)} µs');
}

double _runFor(Duration duration, int Function() body) {
  final watch = Stopwatch()..start();
  var calls = 0;
  while (watch.elapsed < duration) {
    _sink += body();
    calls++;
  }
  return watch.elapsedMicroseconds / calls;
}
