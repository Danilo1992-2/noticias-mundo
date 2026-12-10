import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/url_utils.dart';
import '../data/reader/google_news.dart';
import '../domain/ports.dart';

/// Resolve links do Google News carregando-os numa WebView invisível e
/// capturando a primeira navegação para fora do Google.
class WebViewLinkResolver implements LinkResolver {
  WebViewLinkResolver({this.timeout = const Duration(seconds: 25)});

  final Duration timeout;

  /// WebView em uso; o [LinkResolverHost] a coloca (invisível) na árvore.
  final ValueNotifier<WebViewController?> active = ValueNotifier(null);

  Future<String?>? _running;
  bool _cookieSet = false;

  @override
  bool handles(String url) => GoogleNewsLinks.isGoogleNews(url);

  @override
  Future<String?> resolve(String url) async {
    final decoded = GoogleNewsLinks.decode(url);
    if (decoded != null) return decoded;
    while (_running != null) {
      await _running;
    }
    final job = _resolveInWebView(url);
    _running = job;
    try {
      return await job;
    } finally {
      if (identical(_running, job)) _running = null;
    }
  }

  Future<String?> _resolveInWebView(String url) async {
    final result = Completer<String?>();

    void consider(String? candidate) {
      if (candidate == null || result.isCompleted) return;
      final u = Uri.tryParse(candidate);
      if (u == null || (u.scheme != 'http' && u.scheme != 'https')) return;
      if (isGoogleHost(u.host)) {
        final target = u.queryParameters['url'] ?? u.queryParameters['q'];
        if (u.path == '/url' && target != null && target.startsWith('http')) result.complete(target);
        return;
      }
      result.complete(candidate);
    }

    final controller = WebViewController();
    try {
      if (!_cookieSet) {
        // Evita a tela de consentimento de cookies do Google. Se falhar (ex.:
        // WebView ainda inicializando), segue sem o cookie.
        try {
          await WebViewCookieManager().setCookie(
            const WebViewCookie(name: 'CONSENT', value: 'YES+cb', domain: '.google.com'),
          );
          _cookieSet = true;
        } on Object {
          // tenta de novo na próxima resolução
        }
      }
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (request) {
          final u = Uri.tryParse(request.url);
          if (u != null && (u.scheme == 'http' || u.scheme == 'https') && !isGoogleHost(u.host)) {
            consider(request.url);
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
        onPageStarted: consider,
        onUrlChange: (change) => consider(change.url),
      ));
      active.value = controller;
      await controller.loadRequest(Uri.parse(url));
      return await result.future.timeout(timeout, onTimeout: () => null);
    } catch (_) {
      return null;
    } finally {
      active.value = null;
      unawaited(controller.loadHtmlString('<html></html>').catchError((Object _) {}));
    }
  }
}

/// Mantém a WebView do [WebViewLinkResolver] anexada à janela (1×1 px,
/// transparente), para o Android executar o JavaScript do redirecionamento.
class LinkResolverHost extends StatelessWidget {
  const LinkResolverHost({super.key, required this.resolver, required this.child});

  final WebViewLinkResolver resolver;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topLeft,
      children: [
        child,
        ValueListenableBuilder<WebViewController?>(
          valueListenable: resolver.active,
          builder: (_, controller, _) => controller == null
              ? const SizedBox.shrink()
              : Positioned(
                  left: 0,
                  top: 0,
                  width: 1,
                  height: 1,
                  child: IgnorePointer(
                    child: Opacity(opacity: 0.01, child: WebViewWidget(controller: controller)),
                  ),
                ),
        ),
      ],
    );
  }
}
