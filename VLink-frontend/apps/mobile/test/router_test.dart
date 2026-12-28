import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/router/app_router.dart';

void main() {
  const customerSession = VLinkSessionState(phase: AuthPhase.customer);
  const mechanicSession = VLinkSessionState(phase: AuthPhase.mechanicApproved);
  const pendingMechanicNoShop = VLinkSessionState(
    phase: AuthPhase.mechanicPending,
  );
  const pendingMechanicWithShop = VLinkSessionState(
    phase: AuthPhase.mechanicPending,
    mechanic: MechanicProfile(
      userId: 'm1',
      status: MechanicStatus.pending,
      shopName: 'Test Shop',
    ),
  );
  const blockedSession = VLinkSessionState(phase: AuthPhase.blocked);
  const unauthSession = VLinkSessionState(phase: AuthPhase.unauthenticated);
  const welcomeSession = VLinkSessionState(phase: AuthPhase.welcome);
  const incompleteSession = VLinkSessionState(
    phase: AuthPhase.incompleteProfile,
  );
  const adminSession = VLinkSessionState(phase: AuthPhase.adminOnMobile);
  const errorSession = VLinkSessionState(phase: AuthPhase.error);

  const sharedRoutes = <String>[
    '/notifications',
    '/settings',
    '/settings/change-password',
    '/settings/delete-account',
    '/settings/language',
    '/settings/notifications',
    '/settings/policies',
    '/settings/terms',
    '/settings/privacy',
    '/settings/help',
    '/settings/legal',
    '/support',
    '/support/faq',
    '/feedback',
    '/history',
    '/job/123/detail',
    '/job/123/chat',
    '/job/123/report',
  ];

  const customerOnlyRoutes = <String>[
    '/customer',
    '/customer/vehicles',
    '/customer/request',
    '/customer/profile/edit',
    '/customer/pay-fee',
    '/customer/searching/123',
    '/customer/tracking/123',
    '/customer/inspection-quote/123',
    '/customer/cancel-fee/123',
    '/payment/123',
    '/review/123',
  ];

  const mechanicOnlyRoutes = <String>[
    '/mechanic',
    '/mechanic/rates',
    '/mechanic/job/123',
    '/mechanic/earnings',
    '/mechanic/profile',
    '/mechanic/profile/shop',
    '/mechanic/profile/documents',
  ];

  const publicAuthAndLegalRoutes = <String>[
    '/settings/terms',
    '/settings/privacy',
    '/auth/sign-up',
    '/auth/forgot-password',
    '/auth/verify-email',
  ];

  group('computeMobileRedirect role and route matrix', () {
    test('customer can open all shared and customer routes, blocked from mechanic routes', () {
      for (final route in sharedRoutes) {
        expect(
          computeMobileRedirect(session: customerSession, location: route),
          isNull,
          reason: 'Customer should be allowed on $route',
        );
      }
      for (final route in customerOnlyRoutes) {
        expect(
          computeMobileRedirect(session: customerSession, location: route),
          isNull,
          reason: 'Customer should be allowed on $route',
        );
      }
      for (final route in mechanicOnlyRoutes) {
        expect(
          computeMobileRedirect(session: customerSession, location: route),
          equals(AppRoutes.customer),
          reason: 'Customer must be blocked from $route',
        );
      }
    });

    test('approved mechanic can open all shared and mechanic routes, blocked from customer routes', () {
      for (final route in sharedRoutes) {
        expect(
          computeMobileRedirect(session: mechanicSession, location: route),
          isNull,
          reason: 'Mechanic should be allowed on $route',
        );
      }
      for (final route in mechanicOnlyRoutes) {
        expect(
          computeMobileRedirect(session: mechanicSession, location: route),
          isNull,
          reason: 'Mechanic should be allowed on $route',
        );
      }
      for (final route in customerOnlyRoutes) {
        expect(
          computeMobileRedirect(session: mechanicSession, location: route),
          equals(AppRoutes.mechanic),
          reason: 'Mechanic must be blocked from $route',
        );
      }
    });

    test('pending mechanic routes to application or pending, allows settings/support/notifications', () {
      expect(
        computeMobileRedirect(
          session: pendingMechanicNoShop,
          location: AppRoutes.mechanic,
        ),
        equals(AppRoutes.mechanicApplication),
      );
      expect(
        computeMobileRedirect(
          session: pendingMechanicWithShop,
          location: AppRoutes.mechanic,
        ),
        equals(AppRoutes.mechanicPending),
      );
      for (final route in const [
        '/settings',
        '/settings/terms',
        '/settings/privacy',
        '/support',
        '/notifications',
      ]) {
        expect(
          computeMobileRedirect(
            session: pendingMechanicWithShop,
            location: route,
          ),
          isNull,
        );
      }
    });

    test('Terms, Privacy, sign-up and sign-in open in every auth state including blocked', () {
      final allPhases = <VLinkSessionState>[
        unauthSession,
        welcomeSession,
        blockedSession,
        incompleteSession,
        adminSession,
        errorSession,
        pendingMechanicWithShop,
        customerSession,
        mechanicSession,
      ];
      for (final state in allPhases) {
        for (final route in publicAuthAndLegalRoutes) {
          expect(
            computeMobileRedirect(session: state, location: route),
            isNull,
            reason: '$route must open in ${state.phase}',
          );
        }
      }
      for (final state in const [
        unauthSession,
        welcomeSession,
        blockedSession,
        incompleteSession,
        adminSession,
        errorSession,
      ]) {
        expect(
          computeMobileRedirect(session: state, location: AppRoutes.signIn),
          isNull,
          reason: '/signin must open in ${state.phase}',
        );
      }
    });

    test('blocked, incompleteProfile, adminOnMobile, error redirect protected routes to their gate', () {
      expect(
        computeMobileRedirect(session: blockedSession, location: '/customer'),
        equals(AppRoutes.blocked),
      );
      expect(
        computeMobileRedirect(
          session: incompleteSession,
          location: '/mechanic',
        ),
        equals(AppRoutes.completeProfile),
      );
      expect(
        computeMobileRedirect(session: adminSession, location: '/customer'),
        equals(AppRoutes.adminNotice),
      );
      expect(
        computeMobileRedirect(session: errorSession, location: '/customer'),
        equals(AppRoutes.error),
      );
    });
  });

  group('GoRouter push and pop navigation', () {
    testWidgets('pushing shared and role pages pops back to previous screen', (
      tester,
    ) async {
      final router = GoRouter(
        initialLocation: '/mechanic',
        redirect: (_, state) => computeMobileRedirect(
          session: mechanicSession,
          location: state.matchedLocation,
        ),
        routes: [
          GoRoute(
            path: '/mechanic',
            builder: (context, _) => Scaffold(
              body: Column(
                children: [
                  const Text('Mechanic Home'),
                  TextButton(
                    onPressed: () => context.push('/settings'),
                    child: const Text('Go Settings'),
                  ),
                  TextButton(
                    onPressed: () => context.push('/notifications'),
                    child: const Text('Go Notifications'),
                  ),
                  TextButton(
                    onPressed: () => context.push('/mechanic/rates'),
                    child: const Text('Go Rates'),
                  ),
                ],
              ),
            ),
          ),
          GoRoute(
            path: '/settings',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => context.pop(),
                child: const Text('Settings Screen'),
              ),
            ),
          ),
          GoRoute(
            path: '/notifications',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => context.pop(),
                child: const Text('Notifications Screen'),
              ),
            ),
          ),
          GoRoute(
            path: '/mechanic/rates',
            builder: (context, _) => Scaffold(
              body: TextButton(
                onPressed: () => context.pop(),
                child: const Text('Rates Screen'),
              ),
            ),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      expect(find.text('Mechanic Home'), findsOneWidget);

      await tester.tap(find.text('Go Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Settings Screen'), findsOneWidget);

      await tester.tap(find.text('Settings Screen'));
      await tester.pumpAndSettle();
      expect(find.text('Mechanic Home'), findsOneWidget);

      await tester.tap(find.text('Go Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Notifications Screen'), findsOneWidget);

      await tester.tap(find.text('Notifications Screen'));
      await tester.pumpAndSettle();
      expect(find.text('Mechanic Home'), findsOneWidget);

      await tester.tap(find.text('Go Rates'));
      await tester.pumpAndSettle();
      expect(find.text('Rates Screen'), findsOneWidget);

      await tester.tap(find.text('Rates Screen'));
      await tester.pumpAndSettle();
      expect(find.text('Mechanic Home'), findsOneWidget);
    });
  });
}
