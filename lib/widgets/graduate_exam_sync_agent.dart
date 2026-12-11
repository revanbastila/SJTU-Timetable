import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models/graduate_exam.dart';
import '../services/graduate_exam_reader.dart';
import '../services/graduate_navigation.dart';
import '../services/school_web_auth.dart';
import '../state/app_controller.dart';

/// Uses the same Android WebView cookie store as the timetable login.
class GraduateExamSyncAgent extends StatefulWidget {
  const GraduateExamSyncAgent({super.key, required this.app});
  final AppController app;

  @override
  State<GraduateExamSyncAgent> createState() => _GraduateExamSyncAgentState();
}

class _GraduateExamSyncAgentState extends State<GraduateExamSyncAgent> {
  WebViewController? _web;
  late final Future<void> Function() _loader = _sync;
  Completer<Map<String, dynamic>>? _reply;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.app.loggedIn) {
        widget.app.registerExamLoader(_loader);
      }
    });
  }

  bool _hasChinese(String value) => RegExp(r'[㐀-鿿]').hasMatch(value);

  void _receive(JavaScriptMessage message) {
    final reply = _reply;
    if (reply == null || reply.isCompleted || message.message.length > 400000) {
      return;
    }
    try {
      final data = jsonDecode(message.message);
      if (data is Map<String, dynamic> && data['request'] == _request) {
        reply.complete(data);
      }
    } on FormatException {
      // Ignore messages which are not the result of the current read.
    }
  }

  Future<Map<String, dynamic>> _read(WebViewController web,
      {bool next = false, bool evaluate = false}) async {
    final reply = Completer<Map<String, dynamic>>();
    _reply = reply;
    try {
      final script = graduateExamSyncScript(++_request, next: next);
      if (evaluate) {
        // Some school documents block javascript: navigation through CSP.
        // The bridge still delivers the result without evaluating a JSON value.
        await web.runJavaScript(script).timeout(const Duration(seconds: 3));
      } else {
        await web
            .loadRequest(Uri.parse('javascript:${Uri.encodeComponent(script)}'))
            .timeout(const Duration(seconds: 3));
      }
      return await reply.future.timeout(const Duration(seconds: 3),
          onTimeout: () => const {'kind': 'noReply'});
    } on TimeoutException {
      return const {'kind': 'noReply'};
    } finally {
      if (identical(reply, _reply)) _reply = null;
    }
  }

  Future<void> _sync() async {
    final app = widget.app;
    final account = app.username;
    final generation = app.sessionGeneration;
    bool current() =>
        mounted && app.loggedIn && app.sessionGeneration == generation;
    var failure = GraduateExamSyncState.failed;
    var stage = 'opening';
    int? mainError;
    var sawSchoolLogin = false;
    var reopenedExam = false;
    var missingRouteReads = 0;
    final exams = <String, GraduateExam>{};
    var skippedRows = false;
    try {
      final web = WebViewController();
      final auth = SchoolWebAuthenticator(web);
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.addJavaScriptChannel('GraduateExamBridge',
          onMessageReceived: _receive);
      await web.setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) => mainError = null,
        onWebResourceError: (error) {
          if (error.isForMainFrame == true) mainError = error.errorCode;
        },
        onNavigationRequest: (request) {
          final uri = Uri.tryParse(request.url);
          if (!request.isMainFrame ||
              uri?.scheme == 'javascript' ||
              uri?.toString() == 'about:blank' ||
              (uri?.scheme == 'https' &&
                  (uri?.host == GraduateNavigation.targetHost ||
                      GraduateNavigation.isSsoIntermediate(uri)))) {
            return NavigationDecision.navigate;
          }
          // Identity hosts can use additional paths for an in-progress login.
          if (uri?.scheme == 'https' &&
              GraduateNavigation.identityHosts.contains(uri?.host)) {
            return NavigationDecision.navigate;
          }
          return NavigationDecision.prevent;
        },
      ));
      final platform = web.platform;
      if (platform is AndroidWebViewController) {
        try {
          await const MethodChannel('cn.sjtu.jiaotong_course/web_history')
              .invokeMethod<bool>('installExamReader', {
            'webViewIdentifier': platform.webViewIdentifier,
            'script': graduateExamCaptureScript,
          }).timeout(const Duration(seconds: 4));
        } on PlatformException {
          // Older WebView versions still support reading rendered cells.
        } on MissingPluginException {
          // Unit tests and unsupported platforms use the DOM reader.
        } on TimeoutException {
          // Continue with the DOM reader.
        }
      }
      if (!current()) return;
      setState(() => _web = web);
      await web
          .loadRequest(Uri.parse(GraduateNavigation.examUrl))
          .timeout(const Duration(seconds: 10));
      final stopwatch = Stopwatch()..start();
      final pages = <String>{};
      String? pageCandidate;
      var loginAttempts = 0;
      var chooserAttempted = false;
      var useEvaluate = false;
      while (current() && stopwatch.elapsed < const Duration(seconds: 65)) {
        await Future<void>.delayed(const Duration(milliseconds: 550));
        if (!current()) return;
        final uri = Uri.tryParse(
            await web.currentUrl().timeout(const Duration(seconds: 5)) ?? '');
        if (uri == null || uri.scheme != 'https') continue;
        if (GraduateNavigation.isCallback(uri)) {
          sawSchoolLogin = true;
          stage = 'loginReturn';
          continue;
        }
        if (GraduateNavigation.identityHosts.contains(uri.host)) {
          sawSchoolLogin = true;
          stage = 'schoolLogin';
          SchoolPageInspection inspected;
          try {
            inspected = await auth
                .inspect(GraduateNavigation.targetHost)
                .timeout(const Duration(seconds: 5));
          } catch (_) {
            // OAuth can replace the document while WebView is inspecting it.
            continue;
          }
          if (!current()) return;
          if (inspected.kind == SchoolPageKind.challenge ||
              (inspected.kind == SchoolPageKind.login &&
                  (app.sessionPassword.isEmpty || loginAttempts >= 2))) {
            failure = GraduateExamSyncState.verification;
            break;
          }
          if (inspected.kind == SchoolPageKind.login &&
              inspected.uri?.host == uri.host) {
            loginAttempts++;
            await auth
                .submit(app.sessionUsername, app.sessionPassword,
                    expectedUrl: inspected.uri!.toString())
                .timeout(const Duration(seconds: 5));
            await Future<void>.delayed(const Duration(seconds: 2));
          }
          continue;
        }
        if (!GraduateNavigation.isGraduatePage(uri)) continue;
        stage = 'reading';
        var data = await _read(web, evaluate: useEvaluate);
        if (!current()) return;
        if (data['kind'] == 'noReply' && !useEvaluate) {
          useEvaluate = true;
          data = await _read(web, evaluate: true);
        }
        if (data['kind'] == 'noReply') stage = 'noPageReply';
        if (data['kind'] == 'waiting' && data['recognized'] == true) {
          stage = 'waitingForRows';
        }
        if (data['kind'] == 'waiting' &&
            !GraduateNavigation.isExamRoute(uri) &&
            (sawSchoolLogin || GraduateNavigation.isExamApp(uri))) {
          // jAccount's callback URL does not carry the client-side route.
          // Give the school SPA a chance to restore it, then reopen it once.
          if (++missingRouteReads >= 3 && !reopenedExam && current()) {
            reopenedExam = true;
            stage = 'reopenExam';
            await web
                .loadRequest(Uri.parse(GraduateNavigation.examUrl))
                .timeout(const Duration(seconds: 10));
            continue;
          }
        } else {
          missingRouteReads = 0;
        }
        if (!current()) return;
        if (data['kind'] == 'verification') {
          failure = GraduateExamSyncState.verification;
          break;
        }
        if (data['kind'] != 'page') {
          pageCandidate = null;
          if (data['kind'] == 'login' && !chooserAttempted) {
            chooserAttempted = true;
            await auth
                .clickSsoButton(expectedUrl: uri.toString())
                .timeout(const Duration(seconds: 5));
          }
          continue;
        }
        final rows = data['rows'];
        if (rows is! List) break;
        final rawCaptured = data['captured'];
        final captured = (rawCaptured is List ? rawCaptured : const [])
            .whereType<Map>()
            .map(GraduateExam.parse)
            .whereType<GraduateExam>()
            .toList();
        final signature = jsonEncode([rows, data['source'], data['next']]);
        if (pages.contains(signature)) continue;
        // Wait for a second stable read, including during pagination.
        if (pageCandidate != signature) {
          pageCandidate = signature;
          continue;
        }
        var pageHasIncompleteRows = false;
        for (final row in rows) {
          if (row is! Map) {
            pageHasIncompleteRows = true;
            continue;
          }
          var exam = GraduateExam.parse(row);
          if (exam == null) {
            final candidates = {
              for (final item
                  in captured.where((item) => item.name == row['name']))
                '${item.key}:${item.time}': item,
            };
            // A unique time can fill a clipped cell, but only if any date
            // shown in that cell agrees. Never pick among multiple exams.
            if (candidates.length == 1) {
              final item = candidates.values.single;
              final shownLocation = row['location'];
              exam = GraduateExam.parse({
                ...item.toJson(),
                'date': '${row['date'] ?? ''} ${item.toJson()['date']}',
                if (shownLocation is String &&
                    shownLocation.isNotEmpty &&
                    (_hasChinese(shownLocation) || !_hasChinese(item.location)))
                  'location': shownLocation,
              });
            }
          }
          if (exam != null && !_hasChinese(exam.location)) {
            final original = exam;
            final named = captured.where((item) =>
                item.name == original.name &&
                item.date == original.date &&
                item.start == original.start &&
                item.end == original.end &&
                _hasChinese(item.location));
            final names = named.map((item) => item.location).toSet();
            if (names.length == 1) {
              exam = GraduateExam.parse(
                  {...original.toJson(), 'location': names.single});
            }
          }
          if (exam == null) {
            pageHasIncompleteRows = true;
          } else {
            exams[exam.key] = exam;
          }
        }
        skippedRows |= pageHasIncompleteRows;
        if (skippedRows) stage = 'invalidRows';
        pages.add(signature);
        if (data['next'] != true) {
          if (!skippedRows || exams.isNotEmpty) {
            await app.importGraduateExams(exams.values.toList(), account,
                complete: !skippedRows && data['source'] != 'capture',
                expectedGeneration: generation);
          }
          if (skippedRows && exams.isNotEmpty && current()) {
            app.finishExamSync(generation, GraduateExamSyncState.failed,
                reason: '部分考试缺少完整日期或时间');
          }
          return;
        }
        if (pages.length >= 30) break;
        final next = await _read(web, next: true, evaluate: useEvaluate);
        if (!current()) return;
        if (next['kind'] != 'navigated' && next['kind'] != 'noReply') {
          stage = 'pagination';
          break;
        }
        pageCandidate = null;
      }
    } catch (error) {
      debugPrint('[graduate-exams] sync error: ${error.runtimeType}');
    } finally {
      if (current()) {
        final reason = mainError != null
            ? '学校考试页面加载失败，请重试'
            : switch (stage) {
                'schoolLogin' || 'loginReturn' => '学校登录跳转超时，请重试',
                'noPageReply' => '考试页面未响应，请重试',
                'waitingForRows' => '考试列表尚未加载，请重试',
                'invalidRows' => '未读到完整考试日期和时间',
                'pagination' => '考试列表翻页失败，请重试',
                _ => '未能读取学校考试列表，请重试',
              };
        if (app.examSyncState == GraduateExamSyncState.syncing) {
          debugPrint('[graduate-exams] stage=$stage result=${failure.name} '
              'pageError=${mainError ?? 0} rows=${exams.length}');
        }
        app.finishExamSync(generation, failure, reason: reason);
      }
      if (mounted && _web != null) setState(() => _web = null);
    }
  }

  @override
  void dispose() {
    widget.app.unregisterExamLoader(_loader);
    final reply = _reply;
    if (reply != null && !reply.isCompleted) {
      reply.complete(const {'kind': 'waiting'});
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final web = _web;
    if (web == null) return const SizedBox.shrink();
    // A real viewport keeps responsive menus and virtualized grids mounted.
    // The clipped viewport never covers or accepts input from the schedule.
    return IgnorePointer(
      child: ClipRect(
        child: SizedBox(
          width: 1,
          height: 1,
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: 1024,
            maxWidth: 1024,
            minHeight: 768,
            maxHeight: 768,
            child: Opacity(opacity: 0, child: WebViewWidget(controller: web)),
          ),
        ),
      ),
    );
  }
}
