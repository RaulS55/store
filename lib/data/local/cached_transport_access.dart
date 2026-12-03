import '../../models/transport.dart';
import '../incremental_access.dart';
import '../transport_access.dart';
import 'cached_catalog_access.dart';
import 'hive_catalog_cache.dart';

class CachedTransportAccess implements TransportAccess {
  CachedTransportAccess({
    required IncrementalTransportAccess remote,
    required HiveCatalogCache cache,
    void Function(String message)? log,
  }) : _remote = remote,
       _cached = CachedCatalogAccess<Transport>(
         cache: cache,
         collection: CatalogCollection.transports,
         fromMap: Transport.fromMap,
         toMap: (item) => item.toMap(),
         updatedAtOf: (item) => item.updatedAt,
         createdAtOf: (item) => item.createdAt,
         fetchChanged: remote.fetchChanged,
         watchChanged: remote.watchChanged,
         saveRemote: remote.saveTransport,
         log: log,
       );

  final IncrementalTransportAccess _remote;
  final CachedCatalogAccess<Transport> _cached;

  @override
  String nextTransportId(String companyId) =>
      _remote.nextTransportId(companyId);

  @override
  Stream<List<Transport>> watchTransports(String companyId) {
    return _cached.watch(companyId);
  }

  @override
  Future<void> saveTransport(String companyId, Transport transport) {
    return _cached.save(companyId, transport);
  }
}
