import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:atwill_list/domain/ai.dart';
import 'package:atwill_list/services/ai_assistant.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('发送 OpenAI 兼容视觉请求并解析事件', () async {
    late Map<String, dynamic> receivedBody;
    late String? authorization;
    late String requestPath;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      requestPath = request.uri.path;
      authorization = request.headers.value(HttpHeaders.authorizationHeader);
      receivedBody = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, dynamic>;
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content':
                    '```json\n'
                    '{"events":[{"date":"2026-12-25","start_time":"15:00",'
                    '"end_time":"16:00","title":"接孩子","details":"学校"}]}'
                    '\n```',
              },
            },
          ],
        }),
      );
      await request.response.close();
    });

    final assistant = OpenAiCompatibleAssistant(
      timeout: const Duration(seconds: 5),
    );
    final events = await assistant.extract(
      settings: AiSettings(
        baseUrl: 'http://127.0.0.1:${server.port}/v1/',
        model: 'vision-model',
        apiKey: 'secret',
      ),
      text: '明天下午三点到四点接孩子',
      images: [
        AiInputImage(
          name: 'note.png',
          mimeType: 'image/png',
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
      ],
      now: DateTime(2026, 12, 25, 10),
    );

    expect(requestPath, '/v1/chat/completions');
    expect(authorization, 'Bearer secret');
    expect(receivedBody['model'], 'vision-model');
    expect(events, hasLength(1));
    expect(events.single.title, '接孩子');
    expect(events.single.startTime, '15:00');
    expect(events.single.endTime, '16:00');

    final messages = receivedBody['messages'] as List<dynamic>;
    final systemMessage = messages.first as Map<String, dynamic>;
    expect(systemMessage['content'], contains('2026-12-25'));
    final userMessage = messages.last as Map<String, dynamic>;
    final userContent = userMessage['content'] as List<dynamic>;
    expect(userContent.first['type'], 'text');
    expect(userContent.last['type'], 'image_url');
    final imageUrl =
        (userContent.last as Map<String, dynamic>)['image_url']
            as Map<String, dynamic>;
    expect(imageUrl['url'], 'data:image/png;base64,AQID');
  });

  test('严格拒绝缺少字段的事件 JSON', () {
    expect(
      () => OpenAiCompatibleAssistant.parseEventsJson(
        '{"events":[{"date":"2026-12-25","title":"缺少时间字段"}]}',
      ),
      throwsA(
        isA<AiAssistantException>().having(
          (error) => error.message,
          'message',
          contains('缺少字符串字段'),
        ),
      ),
    );
  });

  test('将常见鉴权错误转换为用户可理解的提示', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      await request.drain<void>();
      request.response.statusCode = HttpStatus.unauthorized;
      request.response.write('{"error":{"message":"invalid key"}}');
      await request.response.close();
    });

    final assistant = OpenAiCompatibleAssistant(
      timeout: const Duration(seconds: 5),
    );
    await expectLater(
      assistant.extract(
        settings: AiSettings(
          baseUrl: 'http://127.0.0.1:${server.port}/v1',
          model: 'vision-model',
          apiKey: 'wrong',
        ),
        text: '整理这件事',
        images: const [],
        now: DateTime(2026, 12, 25),
      ),
      throwsA(
        isA<AiAssistantException>().having(
          (error) => error.message,
          'message',
          'API Key 无效或缺少访问权限',
        ),
      ),
    );
  });

  test('停止请求会关闭连接并抛出取消异常', () async {
    final responseStarted = Completer<void>();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      try {
        await request.drain<void>();
        request.response.bufferOutput = false;
        request.response.write('{"choices":[');
        await request.response.flush();
        if (!responseStarted.isCompleted) {
          responseStarted.complete();
        }
        await request.response.done;
      } catch (_) {
        if (!responseStarted.isCompleted) {
          responseStarted.complete();
        }
      }
    });

    final cancellation = AiRequestCancellation();
    final assistant = OpenAiCompatibleAssistant(
      timeout: const Duration(seconds: 5),
    );
    final request = assistant.extract(
      settings: AiSettings(
        baseUrl: 'http://127.0.0.1:${server.port}/v1',
        model: 'vision-model',
      ),
      text: '等待中的请求',
      images: const [],
      now: DateTime(2026, 12, 25),
      cancellation: cancellation,
    );

    await responseStarted.future.timeout(const Duration(seconds: 2));
    cancellation.cancel();

    await expectLater(request, throwsA(isA<AiRequestCancelledException>()));
  });
}
