import 'package:capstone_application/repositories/consignee_repository.dart';
import 'package:capstone_application/repositories/consignment_products_repository.dart';
import 'package:capstone_application/repositories/consignment_repository.dart';
import 'package:capstone_application/repositories/product_repository.dart';
import 'package:capstone_application/repositories/storage_repository.dart';
import 'package:capstone_application/repositories/lending_repository.dart';
import 'package:capstone_application/repositories/share_capital_repository.dart';
import 'package:capstone_application/repositories/shareholder_repository.dart';
import 'package:capstone_application/repositories/activity_log_repository.dart';
import 'package:capstone_application/repositories/transaction_repository.dart';
import 'package:capstone_application/repositories/notification_repository.dart';
import 'package:capstone_application/viewmodels/add_shareholder_viewmodel.dart';
import 'package:capstone_application/viewmodels/consignee_detail_viewmodel.dart';
import 'package:capstone_application/viewmodels/consignee_viewmodel.dart';
import 'package:capstone_application/viewmodels/consignment_products_viewmodels.dart';
import 'package:capstone_application/viewmodels/notification_viewmodel.dart';
import 'package:capstone_application/viewmodels/share_capital_viewmodel.dart';
import 'package:capstone_application/viewmodels/shareholder_transaction_viewmodel.dart';
import 'package:capstone_application/views/ShareHolder_screens/layouts/app.dart';
import 'package:capstone_application/views/ShareHolder_screens/notification.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app_theme.dart';
import 'repositories/auth_repository.dart';
import 'repositories/daily_inventory_repository.dart';
import 'repositories/grocery_repository.dart';
import 'viewmodels/auth_viewmodel.dart';
import 'viewmodels/consignment_detail_viewmodel.dart';
import 'viewmodels/grocery_viewmodel.dart';
import 'views/login_page.dart';
import 'views/registration_page.dart';
import 'views/app_shell.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://abnrykjlgczqdwxspudw.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImFibnJ5a2psZ2N6cWR3eHNwdWR3Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzkwODk5NzcsImV4cCI6MjA5NDY2NTk3N30.F6IBOTxaXSOLqyxDs7AvVX2OY_tWlNkKocIVPFQ5-d4',
  );

  runApp(const CanteenApp());
}

class CanteenApp extends StatelessWidget {
  const CanteenApp({super.key});

  @override
  Widget build(BuildContext context) {
    final supabaseClient = Supabase.instance.client;

    // Initialize Repositories
    final authRepository = AuthRepository(supabaseClient);
    final consigneeRepository = ConsigneeRepository(supabaseClient);
    final consignmentRepository = ConsignmentRepository(supabaseClient);
    final storageRepository = StorageRepository(supabaseClient);
    final consignmentProductsRepository = ConsignmentProductsRepository(supabaseClient);
    final productRepository = ProductRepository(supabaseClient);
    final dailyInventoryRepository = DailyInventoryRepository(supabaseClient);
    final groceryRepository = GroceryRepository(supabaseClient);
    final activityLogRepository = ActivityLogRepository(supabaseClient);
    final lendingRepository = LendingRepository(supabaseClient, activityLogRepository);
    final shareCapitalRepository = ShareCapitalRepository(supabaseClient);
    final shareholderRepository = ShareholderRepository(supabaseClient);
    final transactionRepository = TransactionRepository(supabaseClient);
    final notificationRepository = NotificationRepository(supabaseClient);

    return MultiProvider(
      providers: [
        // ─── Repositories ──────
        Provider.value(value: authRepository),
        Provider.value(value: consigneeRepository),
        Provider.value(value: consignmentRepository),
        Provider.value(value: storageRepository),
        Provider.value(value: consignmentProductsRepository),
        Provider.value(value: productRepository),
        Provider.value(value: dailyInventoryRepository),
        Provider.value(value: groceryRepository),
        Provider.value(value: lendingRepository),
        Provider.value(value: shareCapitalRepository),
        Provider.value(value: shareholderRepository),
        Provider.value(value: activityLogRepository),
        Provider.value(value: transactionRepository),
        Provider.value(value: notificationRepository),

        // ─── ViewModels ────────────────────────────────────────────
        ChangeNotifierProvider(
          create: (_) => AuthViewModel(authRepository, activityLogRepository),
        ),
        ChangeNotifierProvider(
          create: (_) => ConsigneeViewModel(
            repository: consigneeRepository,
            storageRepository: storageRepository,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => ConsigneeDetailViewModel(
            consigneeRepository: consigneeRepository,
            consignmentRepository: consignmentRepository,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => ConsignmentProductsViewModel(
            consignmentProductsRepository,
            productRepository,
            consigneeRepository,
            storageRepository,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => ConsignmentDetailViewModel(
            consignmentProductsRepository,
            dailyInventoryRepository,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => GroceryViewModel(groceryRepository),
        ),
        
        ChangeNotifierProvider(
          create: (_) => AddShareholderViewModel(
            shareholderRepository: shareholderRepository,
            storageRepository: storageRepository,
            authRepository: authRepository,
          ),
        ),

        // ─── Shareholder ViewModels with ProxyProvider ────────────────
        ChangeNotifierProxyProvider<AuthViewModel, ShareCapitalViewModel>(
          create: (context) => ShareCapitalViewModel(
            shareholderRepository,
            transactionRepository,
            lendingRepository,
          ),
          update: (context, auth, model) {
            if (auth.isAuthenticated && model != null) {
              model.fetchData();
            }
            return model!;
          },
        ),

        ChangeNotifierProxyProvider<AuthViewModel, NotificationViewModel>(
          create: (context) => NotificationViewModel(
            notificationRepository,
            shareholderRepository,
          ),
          update: (context, auth, model) {
            if (auth.isAuthenticated && model != null) {
              model.fetchData();
            }
            return model!;
          },
        ),

        ChangeNotifierProxyProvider<AuthViewModel, ShareholderTransactionViewModel>(
          create: (context) => ShareholderTransactionViewModel(
            transactionRepository,
            shareholderRepository,
          ),
          update: (context, auth, model) {
            if (auth.isAuthenticated && model != null) {
              model.fetchData();
            }
            return model!;
          },
        ),
      ],

      child: MaterialApp(
        title: 'Lending',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        initialRoute: '/login',
        routes: {
          '/login': (context) => const LoginPage(),
          '/register': (context) => const RegistrationPage(),
          '/dashboard': (context) => const AppShell(),
          '/pos': (context) => const AppShell(),
          '/shareholder-dashboard': (context) => const AppLayout(),
          '/notifications': (context) => const NotificationScreen(),
        },
      ),
    );
  }
}
