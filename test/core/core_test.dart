import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mundonews/core/charset.dart';
import 'package:mundonews/core/date_parser.dart';
import 'package:mundonews/core/relative_time.dart';
import 'package:mundonews/core/text_utils.dart';
import 'package:mundonews/core/url_utils.dart';

void main() {
  group('parseFeedDate', () {
    test('RFC 822 com offset numérico', () {
      expect(parseFeedDate('Wed, 10 Dec 2026 12:00:00 +0000'), DateTime.utc(2026, 12, 10, 12));
      expect(parseFeedDate('Wed, 10 Dec 2026 09:00:00 -0300'), DateTime.utc(2026, 12, 10, 12));
    });
    test('RFC 822 com zona nomeada e sem segundos', () {
      expect(parseFeedDate('Thu, 10 Dec 2026 07:00 EST'), DateTime.utc(2026, 12, 10, 12));
      expect(parseFeedDate('10 Dec 2026 12:00:00 GMT'), DateTime.utc(2026, 12, 10, 12));
    });
    test('mês e dia em italiano, português e alemão', () {
      expect(parseFeedDate('gio, 10 dic 2026 08:05:46 +0100'), DateTime.utc(2026, 12, 10, 7, 5, 46));
      expect(parseFeedDate('Qui, 10 Dez 2026 09:00:00 -0300'), DateTime.utc(2026, 12, 10, 12));
      expect(parseFeedDate('Do, 10 Mär 2026 12:00:00 +0000'), DateTime.utc(2026, 3, 10, 12));
    });
    test('ISO 8601', () {
      expect(parseFeedDate('2026-12-10T12:00:00Z'), DateTime.utc(2026, 12, 10, 12));
      expect(parseFeedDate('2026-12-10T09:00:00-03:00'), DateTime.utc(2026, 12, 10, 12));
      expect(parseFeedDate('2026-12-10 13:00:00 +0100'), DateTime.utc(2026, 12, 10, 12));
    });
    test('formato americano com AM/PM', () {
      expect(parseFeedDate('Thu, Dec 10 2026 04:08:52 PM -0500'), DateTime.utc(2026, 12, 10, 21, 8, 52));
      expect(parseFeedDate('Dec 10, 2026 12:30 AM GMT'), DateTime.utc(2026, 12, 10, 0, 30));
      expect(parseFeedDate('Dec 10 2026 12:05 PM'), DateTime.utc(2026, 12, 10, 12, 5));
      expect(parseFeedDate('Dec 10 2026 13:05 PM'), isNull);
    });
    test('data sem fuso usa o fuso padrão informado', () {
      const eastern = Duration(hours: -5);
      expect(parseFeedDate('Thu, Dec 10 2026 04:08:52 PM', defaultOffset: eastern), DateTime.utc(2026, 12, 10, 21, 8, 52));
      expect(parseFeedDate('10 Dec 2026 12:00:00', defaultOffset: eastern), DateTime.utc(2026, 12, 10, 17));
      // Fuso explícito vence o padrão.
      expect(parseFeedDate('10 Dec 2026 12:00:00 +0000', defaultOffset: eastern), DateTime.utc(2026, 12, 10, 12));
    });
    test('feedDateOffset lê só o fuso declarado', () {
      expect(feedDateOffset('Thu, 10 Dec 2026 16:33:08 -0500'), const Duration(hours: -5));
      expect(feedDateOffset('2026-12-10T12:00:00+09:00'), const Duration(hours: 9));
      expect(feedDateOffset('Thu, 10 Dec 2026 16:33:08 EST'), const Duration(hours: -5));
      expect(feedDateOffset('Thu, 10 Dec 2026 16:33:08'), isNull);
      expect(feedDateOffset('2026-12-10T12:00:00'), isNull);
      expect(feedDateOffset(null), isNull);
    });
    test('valores inválidos', () {
      expect(parseFeedDate(null), isNull);
      expect(parseFeedDate(''), isNull);
      expect(parseFeedDate('ontem'), isNull);
    });
  });

  test('formatRelative', () {
    final now = DateTime(2026, 12, 10, 15, 0);
    expect(formatRelative(now.subtract(const Duration(seconds: 20)), now), 'agora');
    expect(formatRelative(now.subtract(const Duration(minutes: 5)), now), 'há 5 min');
    expect(formatRelative(now.subtract(const Duration(hours: 3)), now), 'há 3 h');
    expect(formatRelative(DateTime(2026, 12, 9, 22, 5), now), 'ontem, 22:05');
    expect(formatRelative(DateTime(2026, 12, 1, 8, 0), now), '01/12/2026 08:00');
  });

  group('charset', () {
    test('ISO-8859-1 declarado no XML', () {
      final bytes = latin1.encode('<?xml version="1.0" encoding="ISO-8859-1"?><t>São Paulo</t>');
      expect(decodeBody(bytes), contains('São Paulo'));
    });
    test('cabeçalho tem prioridade e Windows-1252 decodifica aspas curvas', () {
      final bytes = [0x93, ...latin1.encode('Olá'), 0x94];
      expect(decodeBody(bytes, contentType: 'text/xml; charset=windows-1252'), '“Olá”');
    });
    test('UTF-8 inválido sem declaração cai para Windows-1252', () {
      expect(decodeBody(latin1.encode('ação')), 'ação');
      expect(decodeBody(utf8.encode('ação')), 'ação');
    });
  });

  group('texto', () {
    test('stripHtml remove tags e decodifica entidades', () {
      expect(stripHtml('<p>Tom &amp; Jerry&nbsp;<b>hoje</b></p>'), 'Tom & Jerry hoje');
    });
    test('titleKey ignora acentos, caixa e pontuação', () {
      expect(titleKey('São Paulo: Chuva FORTE!'), titleKey('sao paulo chuva forte'));
    });
    test('chunkText respeita o limite e não perde texto', () {
      final text = List.generate(40, (i) => 'Frase número $i, com algum conteúdo.').join(' ');
      final chunks = chunkText(text, 120);
      expect(chunks.every((c) => c.length <= 120), isTrue);
      expect(chunks.join(' ').replaceAll(' ', ''), text.replaceAll(' ', ''));
    });
    test('chunkText quebra frase gigante sem pontuação', () {
      final text = List.filled(100, 'palavra').join(' ');
      final chunks = chunkText(text, 50);
      expect(chunks.every((c) => c.length <= 50), isTrue);
      expect(chunks.join(' '), text);
    });
  });

  test('urlKey remove rastreamento e normaliza', () {
    expect(urlKey('https://www.site.com/a/?utm_source=x&id=2#top'), 'site.com/a?id=2');
    expect(urlKey('http://site.com/a'), urlKey('https://www.site.com/a/'));
    expect(urlKey('https://news.google.com/rss/articles/CBMi?oc=5'), 'news.google.com/rss/articles/CBMi');
  });
}
