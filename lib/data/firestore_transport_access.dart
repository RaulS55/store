import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/transport.dart';
import 'firestore_query.dart';
import 'firestore_watch.dart';
import 'incremental_access.dart';

class FirestoreTransportAccess implements IncrementalTransportAccess {
  FirestoreTransportAccess({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _transports(String companyId) {
    return _db.collection('companies').doc(companyId).collection('transports');
  }

  @override
  String nextTransportId(String companyId) {
    return _transports(companyId).doc().id;
  }

  @override
  Stream<List<Transport>> watchTransports(String companyId) {
    return watchFirestoreQuery(
      collection: _transports(companyId),
      filters: const [FirestoreFilter.isNull('deletedAt')],
      fromMap: Transport.fromMap,
      label: 'Transports',
      compare: (a, b) => b.createdAt.compareTo(a.createdAt),
    );
  }

  @override
  Future<List<Transport>> fetchChanged(String companyId, DateTime? since) {
    return fetchFirestoreQuery(
      collection: _transports(companyId),
      filters: catalogSyncFilters(since),
      fromMap: Transport.fromMap,
      label: 'Transport',
      compare: (a, b) => b.createdAt.compareTo(a.createdAt),
    );
  }

  @override
  Stream<List<Transport>> watchChanged(String companyId, DateTime since) {
    return watchFirestoreQuery(
      collection: _transports(companyId),
      filters: catalogSyncFilters(since),
      fromMap: Transport.fromMap,
      label: 'Transports delta',
      compare: (a, b) => b.createdAt.compareTo(a.createdAt),
    );
  }

  @override
  Future<void> saveTransport(String companyId, Transport transport) {
    return _transports(companyId).doc(transport.id).set(transport.toMap());
  }
}
