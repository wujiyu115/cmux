import 'package:uuid/uuid.dart';

import '../chat/agent_graph_runner.dart';
import '../chat/agent_graph_template_store.dart';
import '../chat/agent_task_board.dart';

/// A ticket covers the exact pair of workspace graph and shared library the
/// user reviewed. Only the ticket travels on normal graph refreshes.
final _reviews = Expando<_Review>();

class _Review {
  _Review(this.graph, this.libraryRevision) : graphRevision = graph?.revision;
  final AgentTaskGraph? graph;
  final int? graphRevision;
  final int libraryRevision;
  final String ticket = const Uuid().v4();

  bool matches(AgentTaskGraph? current, AgentGraphTemplateStore store) =>
      identical(current, graph) &&
      current?.revision == graphRevision &&
      store.revision.value == libraryRevision;
}

String graphTemplateTicket(
  AgentTaskGraph? graph,
  AgentGraphTemplateStore store,
) {
  var review = _reviews[store];
  if (review == null || !review.matches(graph, store)) {
    review = _Review(graph, store.revision.value);
    _reviews[store] = review;
  }
  return review.ticket;
}

/// All task definitions come from this workspace on the desktop. The phone
/// sends a name to save the current graph or a stored ID to apply/delete.
Future<Map<String, Object?>> pairingGraphTemplates(
  AgentTaskBoard board,
  String workspaceId,
  Map<String, Object?> params,
  bool Function() active,
) async {
  const rejected = <String, Object?>{'ok': false};
  if (!active() || workspaceId.trim().isEmpty) return rejected;
  final root = board.templateStore;
  if (root == null) return rejected;
  final store = root.forWorkspace(workspaceId);
  if (store.writing) return rejected;
  final graph = board.graphOf(workspaceId);
  if (params['op'] == 'list') {
    return {
      'ok': true,
      'templateTicket': graphTemplateTicket(graph, store),
      'items': [
        for (final template in store.list().take(
          AgentGraphTemplateStore.maxTemplates,
        ))
          {
            'id': template.id,
            'name': template.name,
            'count': template.tasks.length,
          },
      ],
    };
  }
  final review = _reviews[store];
  if (review == null || params['ticket'] != review.ticket) return rejected;
  bool valid() =>
      active() &&
      identical(board.templateStore, root) &&
      identical(_reviews[store], review) &&
      review.matches(board.graphOf(workspaceId), store);
  if (!valid()) return rejected;
  switch (params['op']) {
    case 'save':
      final name = params['name'];
      if (graph == null ||
          graph.tasks.isEmpty ||
          name is! String ||
          name.length > agentGraphTemplateMaxNameLength ||
          name.trim().isEmpty ||
          name.contains(RegExp(r'[\x00-\x1f\x7f-\x9f\u2028\u2029]'))) {
        return rejected;
      }
      final saved = await store.save(
        name: name,
        tasks: graph.tasks,
        active: valid,
      );
      return {'ok': saved != null};
    case 'delete':
    case 'apply':
      final id = params['id'];
      if (id is! String || id.isEmpty || id.length > 128) return rejected;
      final template = store
          .list()
          .take(AgentGraphTemplateStore.maxTemplates)
          .where((t) => t.id == id)
          .firstOrNull;
      if (template == null || !valid()) return rejected;
      if (params['op'] == 'delete') {
        return {'ok': await store.deleteTemplate(id, active: valid)};
      }
      final target = graph ?? board.graphFor(workspaceId);
      return {'ok': applyAgentGraphTemplate(target, template)};
    default:
      throw const FormatException();
  }
}
