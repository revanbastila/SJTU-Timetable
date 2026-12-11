import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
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
      {bool next = false}) async {
    final reply = Completer<Map<String, dynamic>>();
    _reply = reply;
    try {
      final script = graduateExamSyncScript(++_request, next: next);
      await web
          .loadRequest(Uri.parse('javascript:${Uri.encodeComponent(script)}'))
          .timeout(const Duration(seconds: 3));
      return await reply.future.timeout(const Duration(seconds: 3),
          onTimeout: () => const {'kind': 'waiting'});
    } on TimeoutException {
      return const {'kind': 'waiting'};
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
    try {
      final web = WebViewController();
      final auth = SchoolWebAuthenticator(web);
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.addJavaScriptChannel('GraduateExamBridge',
          onMessageReceived: _receive);
      await web.setNavigationDelegate(NavigationDelegate(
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
      if (!current()) return;
      setState(() => _web = web);
      await web
          .loadRequest(Uri.parse(GraduateNavigation.examUrl))
          .timeout(const Duration(seconds: 10));
      final stopwatch = Stopwatch()..start();
      final exams = <String, GraduateExam>{};
      final pages = <String>{};
      String? pageCandidate;
      var loginAttempts = 0;
      var chooserAttempted = false;
      while (current() && stopwatch.elapsed < const Duration(seconds: 65)) {
        await Future<void>.delayed(const Duration(milliseconds: 550));
        if (!current()) return;
        final uri = Uri.tryParse(
            await web.currentUrl().timeout(const Duration(seconds: 5)) ?? '');
        if (uri == null || uri.scheme != 'https') continue;
        if (GraduateNavigation.isCallback(uri)) continue;
        if (GraduateNavigation.identityHosts.contains(uri.host)) {
          final inspected = await auth
              .inspect(GraduateNavigation.targetHost)
              .timeout(const Duration(seconds: 5));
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
        final data = await _read(web);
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
        final signature = jsonEncode(rows);
        if (pages.contains(signature)) continue;
        // Wait for a second stable read, including during pagination.
        if (pageCandidate != signature) {
          pageCandidate = signature;
          continue;
        }
        final parsed = rows.whereType<Map>().map(GraduateExam.parse).toList();
        if (parsed.length != rows.length ||
            parsed.any((exam) => exam == null)) {
          break;
        }
        pages.add(signature);
        for (final exam in parsed.whereType<GraduateExam>()) {
          exams[exam.key] = exam;
        }
        if (data['next'] != true) {
          await app.importGraduateExams(exams.values.toList(), account,
              complete: true, expectedGeneration: generation);
          return;
        }
        if (pages.length >= 30) break;
        final next = await _read(web, next: true);
        if (!current()) return;
        if (next['kind'] != 'navigated') break;
        pageCandidate = null;
      }
    } catch (error) {
      debugPrint('[graduate-exams] sync error: ${error.runtimeType}');
    } finally {
      if (current()) app.finishExamSync(generation, failure);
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
