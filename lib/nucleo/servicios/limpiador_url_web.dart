import 'dart:js_interop';

@JS('window.history.replaceState')
external void _replaceState(JSAny? data, JSString title, JSString url);

/// Elimina los parámetros de retorno de Stripe (`recarga`, `recargaId`) de la
/// barra de direcciones sin recargar la página, evitando que F5 repita avisos.
void limpiarParametrosRetornoUrl() {
  try {
    final uri = Uri.base;
    if (!uri.queryParameters.containsKey('recarga') &&
        !uri.queryParameters.containsKey('recargaId')) {
      return;
    }
    final restantes = Map<String, String>.from(uri.queryParameters)
      ..remove('recarga')
      ..remove('recargaId');
    final limpia = uri.replace(
      queryParameters: restantes.isEmpty ? null : restantes,
    );
    final rutaRelativa =
        '${limpia.path.isEmpty ? '/' : limpia.path}'
        '${limpia.hasQuery ? '?${limpia.query}' : ''}'
        '${limpia.hasFragment ? '#${limpia.fragment}' : ''}';
    _replaceState(null, ''.toJS, rutaRelativa.toJS);
  } catch (_) {
    // Si el navegador restringe history.replaceState, continuamos sin error.
  }
}
