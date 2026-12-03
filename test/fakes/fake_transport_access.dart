import 'dart:async';

import 'package:store_app/data/transport_access.dart';
import 'package:store_app/models/transport.dart';

class FakeTransportAccess implements TransportAccess {
  final transports = <String, Map<String, Transport>>{};
  final _controllers = <String, StreamController<List<Transport>>>{};
  var _seq = 0;

  String _id() => 't-fake-${++_seq}';

  StreamController<List<Transport>> _controller(String companyId) {
    return _controllers.putIfAbsent(
      companyId,
      StreamController<List<Transport>>.broadcast,
    );
  }

  List<Transport> _list(String companyId) {
    final list = [...?transports[companyId]?.values];
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  String nextTransportId(String companyId) => _id();

  @override
  Stream<List<Transport>> watchTransports(String companyId) async* {
    yield _list(companyId);
    yield* _controller(companyId).stream;
  }

  @override
  Future<void> saveTransport(String companyId, Transport transport) async {
    transports.putIfAbsent(companyId, () => {})[transport.id] = transport;
    _controller(companyId).add(_list(companyId));
  }
}
