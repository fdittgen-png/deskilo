// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which way a test business goes live. One of its own, or of two test sides, is declared real by an owner, once its sample
// data is gone and unless it ever had a chosen date. One whose real side is known is never declared itself, but taken over
// there by whoever may deploy; and what could not be read about the real side keeps nobody out.
import 'package:deskilo/features/workspace/domain/go_live_way.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_pair.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_test/flutter_test.dart';

Workspace _side(String id, String environment, {String pair = 'pair-1'}) =>
    Workspace(
      id: id,
      name: id,
      countryCode: 'FR',
      currencyCode: 'EUR',
      timezone: 'Europe/Paris',
      inviteCode: 'CODE$id',
      environment: environment,
      pairId: pair,
    );

GoLiveWay _way(
  Workspace business, {
  Workspace? other,
  RealSideRights there = (deploymentsOn: null, guideOn: null, held: null),
  bool owner = true,
  bool staysTest = false,
  bool sampleData = false,
}) => goLiveWayOf(
  business: business,
  other: other,
  there: there,
  actsAsOwner: owner,
  staysTest: staysTest,
  sampleData: sampleData,
);

Matcher _refusedAs(NoWayLive why) =>
    isA<NotLiveByThisPerson>().having((w) => w.why, 'why', why);

Matcher _over({required bool toDeployment}) => isA<TakenOverByRealSide>()
    .having((w) => w.toDeployment, 'toDeployment', toDeployment);

void main() {
  const deploys = {
    WorkspacePermission.deployToProd,
    WorkspacePermission.deployToDev,
  };
  final alone = _side('one', 'dev', pair: '');
  final test_ = _side('test', 'dev');
  final real = _side('real', 'prod');

  test('a business of its own is declared real by its owner alone', () {
    expect(_way(alone), isA<DeclaredReal>());
    expect(_way(alone, owner: false), _refusedAs(NoWayLive.notItsOwner));
  });

  test('one that ever had a chosen date never goes live, whoever asks', () {
    expect(_way(alone, staysTest: true), _refusedAs(NoWayLive.staysTest));
    expect(
      _way(alone, staysTest: true, owner: false),
      _refusedAs(NoWayLive.staysTest),
    );
  });

  test('sample data goes first, and only who can go live is told', () {
    expect(_way(alone, sampleData: true), isA<SampleDataFirst>());
    expect(
      _way(alone, sampleData: true, owner: false),
      _refusedAs(NoWayLive.notItsOwner),
    );
    expect(
      _way(alone, sampleData: true, staysTest: true),
      _refusedAs(NoWayLive.staysTest),
    );
  });

  test('two test sides have no real one: the open one is declared', () {
    expect(_way(test_, other: _side('other', 'dev')), isA<DeclaredReal>());
  });

  test('a real side the person is not in is no way for them, not even for the owner of the test side', () {
    expect(_way(test_), _refusedAs(NoWayLive.realSideNotOpen));
  });

  test('the real side takes over: its deployment while it is on, else the page that switches it on', () {
    const configures = {...deploys, WorkspacePermission.manageConfiguration};
    expect(
      _way(test_, other: real, there: (deploymentsOn: true, guideOn: true, held: configures)),
      _over(toDeployment: true),
    );
    expect(
      _way(test_, other: real, there: (deploymentsOn: false, guideOn: true, held: configures)),
      _over(toDeployment: false),
    );
    // the test side alone had the chosen date, and nobody has to own it
    expect(
      _way(
        test_,
        other: real,
        there: (deploymentsOn: true, guideOn: true, held: configures),
        owner: false,
        staysTest: true,
      ),
      _over(toDeployment: true),
    );
  });

  test('nobody is sent to the check page of a real side that has no setup guide', () {
    const configures = {...deploys, WorkspacePermission.manageConfiguration};
    expect(
      _way(
        test_,
        other: real,
        there: (deploymentsOn: false, guideOn: false, held: configures),
      ),
      _over(toDeployment: true),
    );
  });

  test('who may deploy there but not configure it is never sent to a page that is closed to them', () {
    expect(
      _way(test_, other: real, there: (deploymentsOn: false, guideOn: true, held: deploys)),
      _over(toDeployment: true),
    );
  });

  test('without the right to deploy to the real side there is no way', () {
    const held = {
      WorkspacePermission.manageConfiguration,
      WorkspacePermission.deployToDev,
    };
    expect(
      _way(test_, other: real, there: (deploymentsOn: true, guideOn: true, held: held)),
      _refusedAs(NoWayLive.mayNotDeploy),
    );
    expect(
      _way(test_, other: real, there: (deploymentsOn: true, guideOn: true, held: {})),
      _refusedAs(NoWayLive.mayNotDeploy),
    );
  });

  test(
    'what could not be read there sends the person to the page that asks again',
    () {
      expect(_way(test_, other: real), _over(toDeployment: true));
    },
  );

  test('the other side of a pair is found by the pair, never among businesses of their own', () {
    expect(otherSideOf(test_, [test_, alone, real]), real);
    expect(otherSideOf(alone, [alone, _side('two', 'prod', pair: '')]), isNull);
    expect(otherSideOf(test_, [test_, alone]), isNull);
  });
}
