import 'package:flutter/material.dart';

import 'app.dart';
import 'features/work_orders/data/demo_work_orders_repository.dart';

void main() {
  runApp(const FieldOpsApp(repository: DemoWorkOrdersRepository()));
}
