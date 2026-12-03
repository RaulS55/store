import '../models/transport.dart';

abstract class TransportAccess {
  String nextTransportId(String companyId);

  Stream<List<Transport>> watchTransports(String companyId);

  Future<void> saveTransport(String companyId, Transport transport);
}
