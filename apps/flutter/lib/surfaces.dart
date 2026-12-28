import 'dart:async';

import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:health_expert_renderer/health_expert_renderer.dart';

/// A message the processor refused, kept for the record rather than thrown.
class RejectedMessage {
  RejectedMessage({required this.at, this.surfaceId, required this.message});

  final DateTime at;
  final String? surfaceId;
  final String message;
}

/// The app's surfaces, held by the A2UI SDK.
///
/// One [MessageProcessor] for the whole conversation — every inline card and
/// the standing home panel — so pressing something in one is answered in
/// another. Everything a surface does (binding, functions, checks, two-way
/// input, actions) is the SDK's; this class is the one place the app talks
/// to it.
///
/// What goes back to the agent with every request, all of it the SDK's own:
///
///   - `a2uiRendererCapabilities`, so the agent knows which catalogs this
///     renderer draws;
///   - `a2uiRendererDataModel`, the data model of every surface that asked to
///     send one;
///   - the `{version, action}` message of every press.
class Surfaces extends ChangeNotifier {
  Surfaces._(CatalogImplementation catalog) {
    _processor = MessageProcessor<ComponentImplementation>(
      catalogs: [catalog],
      defaultVersion: A2uiProtocolVersion.v1_0,
      unifiedOutbound: true,
      outboundListener: _handleOutbound,
    );
    _processor.model.onSurfaceCreated.subscribe((_) => notifyListeners());
    _processor.model.onSurfaceDeleted.subscribe((_) => notifyListeners());
  }

  /// Loads the bundled health catalog and opens a fresh renderer.
  static Future<Surfaces> load() async =>
      Surfaces._(await loadHealthCatalogBundle());

  late final MessageProcessor<ComponentImplementation> _processor;
  final List<RendererToAgentMessage> _outbound = [];

  /// What the processor refused, kept for the record rather than thrown.
  final List<RejectedMessage> rejected = [];

  /// Called after an action is queued by a press, so the agent can answer
  /// it (the web client's `surfaces.onPress`).
  void Function()? onOutbound;

  /// Applies a batch, one message at a time, so one bad message costs only
  /// itself.
  void apply(List<Object?> messages) {
    for (final Object? message in messages) {
      for (final ErrorMessage error in _processor.processMessagesWithErrors([
        message,
      ])) {
        _record(error);
      }
    }
    notifyListeners();
  }

  /// Everything the agent should hear about this renderer, for the next
  /// request.
  Map<String, Object?> metadata() {
    final A2uiRendererCapabilities capabilities = _processor
        .getRendererCapabilities(
          const CapabilitiesOptions(versions: [A2uiProtocolVersion.v1_0]),
        );
    final Map<String, Object?>? dataModel = _processor.getRendererDataModel(
      version: A2uiProtocolVersion.v1_0,
    );
    return {
      'a2uiRendererCapabilities': capabilities.toJson(),
      'a2uiRendererDataModel': ?dataModel,
    };
  }

  List<String> ids() => [
    for (final SurfaceModel<ComponentImplementation> surface
        in _processor.model.allSurfaces)
      surface.id,
  ];

  SurfaceModel<ComponentImplementation>? get(String id) =>
      _processor.model.getSurface(id);

  /// Whether the surface exists and its root component is in.
  bool has(String id) {
    final SurfaceModel<ComponentImplementation>? surface = get(id);
    return surface != null && surface.componentsModel.has('root');
  }

  /// Empties the queue of renderer messages to send with the next request.
  List<RendererToAgentMessage> takeOutbound() {
    final List<RendererToAgentMessage> out = List.of(_outbound);
    _outbound.clear();
    return out;
  }

  void clear() {
    for (final String id in ids()) {
      _processor.processMessagesWithErrors([
        {
          'version': '1.0',
          'deleteSurface': {'surfaceId': id},
        },
      ]);
    }
    _outbound.clear();
    notifyListeners();
  }

  void _handleOutbound(RendererToAgentMessage message) {
    if (message is ActionMessage) {
      _outbound.add(message);
      onOutbound?.call();
    } else if (message is ErrorMessage) {
      _record(message);
    }
  }

  void _record(ErrorMessage message) {
    final String? surfaceId = message.error.surfaceId;
    final String text = message.error.message;
    // The processor both forwards an error to the outbound listener and
    // returns it from processMessagesWithErrors; record it once.
    if (rejected.isNotEmpty &&
        rejected.last.message == text &&
        rejected.last.surfaceId == surfaceId) {
      return;
    }
    rejected.add(
      RejectedMessage(at: DateTime.now(), surfaceId: surfaceId, message: text),
    );
    if (rejected.length > 50) rejected.removeAt(0);
    debugPrint('[a2ui] rejected a message: $text');
  }
}
