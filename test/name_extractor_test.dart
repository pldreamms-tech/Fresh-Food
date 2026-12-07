import 'package:baoxianji/logic/name_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads the milk carton name and ignores the small print', () {
    final name = extractProductName(const [
      OcrLine('纯牛奶', boxHeight: 80),
      OcrLine('PURE MILK', boxHeight: 28),
      OcrLine('净含量：1L', boxHeight: 20),
      OcrLine('保质期：7天', boxHeight: 20),
    ]);
    expect(name, '纯牛奶');
  });

  test('keeps a short brand line that contains the product', () {
    expect(
      extractProductName(const [
        OcrLine('伊利', boxHeight: 120),
        OcrLine('三元纯牛奶', boxHeight: 64),
      ]),
      '三元纯牛奶',
    );
  });

  test('title beats an ingredients line', () {
    expect(
      extractProductName(const [
        OcrLine('配料：生牛乳、白砂糖', boxHeight: 30),
        OcrLine('原味酸奶', boxHeight: 70),
      ]),
      '原味酸奶',
    );
  });

  test('known foods on the home screen', () {
    expect(extractProductName(const [OcrLine('全麦面包', boxHeight: 60)]), '全麦面包');
    expect(extractProductName(const [OcrLine('土鸡蛋', boxHeight: 60)]), '土鸡蛋');
    expect(extractProductName(const [OcrLine('生抽酱油', boxHeight: 50)]), '生抽酱油');
  });

  test('english packaging falls back when there is no chinese name', () {
    expect(
      extractProductName(const [
        OcrLine('PURE MILK', boxHeight: 40),
        OcrLine('NET 1L', boxHeight: 16),
      ]),
      '纯牛奶',
    );
  });

  test('unreadable pictures fail clearly', () {
    expect(extractProductName(const []), isNull);
    expect(
      extractProductName(const [
        OcrLine('123456', boxHeight: 40),
        OcrLine('http://example.com', boxHeight: 20),
        OcrLine('净含量：1L', boxHeight: 24),
      ]),
      isNull,
    );
  });

  test('a large unknown name is kept when it looks like a title', () {
    expect(extractProductName(const [OcrLine('老干妈豆豉', boxHeight: 72)]), '老干妈豆豉');
  });
}
