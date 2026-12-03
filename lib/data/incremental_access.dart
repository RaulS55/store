import '../models/customer.dart';
import '../models/expense.dart';
import '../models/lot.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../models/transport.dart';
import 'customer_access.dart';
import 'expense_access.dart';
import 'lot_access.dart';
import 'order_access.dart';
import 'product_access.dart';
import 'transport_access.dart';

abstract class IncrementalProductAccess implements ProductAccess {
  Future<List<Product>> fetchChanged(String companyId, DateTime? since);

  Stream<List<Product>> watchChanged(String companyId, DateTime since);
}

abstract class IncrementalCustomerAccess implements CustomerAccess {
  Future<List<Customer>> fetchChanged(String companyId, DateTime? since);

  Stream<List<Customer>> watchChanged(String companyId, DateTime since);
}

abstract class IncrementalOrderAccess implements OrderAccess {
  Future<List<DraftOrder>> fetchChanged(String companyId, DateTime? since);

  Stream<List<DraftOrder>> watchChanged(String companyId, DateTime since);
}

abstract class IncrementalLotAccess implements LotAccess {
  Future<List<Lot>> fetchChanged(String companyId, DateTime? since);

  Stream<List<Lot>> watchChanged(String companyId, DateTime since);
}

abstract class IncrementalExpenseAccess implements ExpenseAccess {
  Future<List<Expense>> fetchChanged(String companyId, DateTime? since);

  Stream<List<Expense>> watchChanged(String companyId, DateTime since);
}

abstract class IncrementalTransportAccess implements TransportAccess {
  Future<List<Transport>> fetchChanged(String companyId, DateTime? since);

  Stream<List<Transport>> watchChanged(String companyId, DateTime since);
}
