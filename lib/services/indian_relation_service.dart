import '../models/tree_models.dart';

class SmartRelationSuggestion {
  final String label;
  final String relationType; // 'parent', 'spouse', 'child', 'sibling'
  final String gender; // 'male' or 'female'
  final Person anchorRelative;

  SmartRelationSuggestion({
    required this.label,
    required this.relationType,
    required this.gender,
    required this.anchorRelative,
  });
}

class IndianRelationService {
  /// Returns natural Indian/English relation label of [target] from [anchor]'s perspective.
  static String getRelationLabel({
    required Person anchor,
    required Person target,
    required List<Person> allPeople,
    required List<TreeRelationship> relationships,
  }) {
    if (anchor.id == target.id) return 'Self (You)';

    final Map<String, Person> byId = {for (final p in allPeople) p.id: p};
    final Map<String, List<String>> parentsOf = {};
    final Map<String, List<String>> childrenOf = {};
    final Map<String, List<String>> spousesOf = {};

    for (final r in relationships) {
      if (r.relationType == 'spouse') {
        spousesOf.putIfAbsent(r.personAId, () => []).add(r.personBId);
        spousesOf.putIfAbsent(r.personBId, () => []).add(r.personAId);
      } else {
        childrenOf.putIfAbsent(r.personAId, () => []).add(r.personBId);
        parentsOf.putIfAbsent(r.personBId, () => []).add(r.personAId);
      }
    }

    final queue = <MapEntry<String, List<String>>>[
      MapEntry(anchor.id, const []),
    ];
    final visited = <String>{anchor.id};

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      final currId = current.key;
      final path = current.value;

      if (currId == target.id) {
        return _resolvePath(path, target, byId);
      }

      if (path.length >= 4) continue;

      for (final pId in parentsOf[currId] ?? const <String>[]) {
        if (visited.add(pId)) {
          queue.add(MapEntry(pId, [...path, 'P:$pId']));
        }
      }
      for (final cId in childrenOf[currId] ?? const <String>[]) {
        if (visited.add(cId)) {
          queue.add(MapEntry(cId, [...path, 'C:$cId']));
        }
      }
      for (final sId in spousesOf[currId] ?? const <String>[]) {
        if (visited.add(sId)) {
          queue.add(MapEntry(sId, [...path, 'S:$sId']));
        }
      }
    }

    return 'Parivaar';
  }

  static String _resolvePath(
    List<String> rawPath,
    Person target,
    Map<String, Person> byId,
  ) {
    final steps = rawPath.map((s) => s.split(':')[0]).join('');
    final ids = rawPath.map((s) => s.split(':')[1]).toList();
    final isMale = target.gender.toLowerCase() == 'male';

    Person? stepPerson(int idx) => idx < ids.length ? byId[ids[idx]] : null;

    switch (steps) {
      case 'P':
        return isMale ? 'Papa (Father)' : 'Maa (Mother)';
      case 'C':
        return isMale ? 'Beta' : 'Beti';
      case 'S':
        return isMale ? 'Pati (Husband)' : 'Patni (Wife)';

      case 'PP':
        final parent = stepPerson(0);
        final isPaternal = (parent?.gender.toLowerCase() ?? 'male') == 'male';
        if (isPaternal) {
          return isMale ? 'Dada' : 'Dadi';
        } else {
          return isMale ? 'Nana' : 'Nani';
        }

      case 'PPP':
        return isMale ? 'Pardada' : 'Pardadi';

      case 'PC':
        return isMale ? 'Bhai' : 'Behen';

      case 'PCS':
        return isMale ? 'Jija' : 'Bhabhi';

      case 'SP':
        return isMale ? 'Sasur' : 'Saas';

      case 'SPC':
        final spouse = stepPerson(0);
        final spouseIsMale = (spouse?.gender.toLowerCase() ?? 'male') == 'male';
        if (spouseIsMale) {
          return isMale ? 'Devar / Jeth' : 'Nanad';
        } else {
          return isMale ? 'Sala' : 'Sali';
        }

      case 'CS':
        return isMale ? 'Damad' : 'Bahu';

      case 'CC':
        final child = stepPerson(0);
        final throughSon = (child?.gender.toLowerCase() ?? 'male') == 'male';
        if (throughSon) {
          return isMale ? 'Pota' : 'Poti';
        } else {
          return isMale ? 'Nati' : 'Natin';
        }

      case 'PPC':
        final parent = stepPerson(0);
        final isPaternal = (parent?.gender.toLowerCase() ?? 'male') == 'male';
        if (isPaternal) {
          return isMale ? 'Uncle (Chacha)' : 'Bua';
        } else {
          return isMale ? 'Uncle (Mama)' : 'Mausi';
        }

      case 'PPCS':
        final parent = stepPerson(0);
        final ua = stepPerson(1);
        final isPaternal = (parent?.gender.toLowerCase() ?? 'male') == 'male';
        final uaIsMale = (ua?.gender.toLowerCase() ?? 'male') == 'male';
        if (isPaternal) {
          return uaIsMale ? 'Aunt (Chachi)' : 'Fufa';
        } else {
          return uaIsMale ? 'Aunt (Mami)' : 'Mausa';
        }

      case 'PPCC':
        return isMale ? 'Cousin Bhai' : 'Cousin Behen';

      case 'PCC':
        final sibling = stepPerson(0);
        final sibIsMale = (sibling?.gender.toLowerCase() ?? 'male') == 'male';
        if (sibIsMale) {
          return isMale ? 'Bhatija' : 'Bhatiji';
        } else {
          return isMale ? 'Bhanja' : 'Bhanji';
        }

      default:
        return 'Parivaar';
    }
  }

  /// Auto-generates smart missing family node prompts based on the clicked person's existing links.
  static List<SmartRelationSuggestion> getSmartSuggestions({
    required Person anchor,
    required List<Person> allPeople,
    required List<TreeRelationship> relationships,
  }) {
    final suggestions = <SmartRelationSuggestion>[];
    final Map<String, Person> byId = {for (final p in allPeople) p.id: p};

    final parentIds = relationships
        .where((r) => r.relationType != 'spouse' && r.personBId == anchor.id)
        .map((r) => r.personAId)
        .toList();
    final parents = parentIds.map((id) => byId[id]).whereType<Person>().toList();

    final spouseIds = relationships
        .where((r) =>
            r.relationType == 'spouse' &&
            (r.personAId == anchor.id || r.personBId == anchor.id))
        .map((r) => r.personAId == anchor.id ? r.personBId : r.personAId)
        .toList();

    final hasFather = parents.any((p) => p.gender.toLowerCase() == 'male');
    final hasMother = parents.any((p) => p.gender.toLowerCase() == 'female');

    if (!hasFather) {
      suggestions.add(SmartRelationSuggestion(
        label: '+ Papa',
        relationType: 'parent',
        gender: 'male',
        anchorRelative: anchor,
      ));
    }
    if (!hasMother) {
      suggestions.add(SmartRelationSuggestion(
        label: '+ Maa',
        relationType: 'parent',
        gender: 'female',
        anchorRelative: anchor,
      ));
    }

    if (spouseIds.isEmpty) {
      final isMale = anchor.gender.toLowerCase() == 'male';
      suggestions.add(SmartRelationSuggestion(
        label: isMale ? '+ Patni (Wife)' : '+ Pati (Husband)',
        relationType: 'spouse',
        gender: isMale ? 'female' : 'male',
        anchorRelative: anchor,
      ));
    }

    suggestions.add(SmartRelationSuggestion(
      label: '+ Beta',
      relationType: 'child',
      gender: 'male',
      anchorRelative: anchor,
    ));
    suggestions.add(SmartRelationSuggestion(
      label: '+ Beti',
      relationType: 'child',
      gender: 'female',
      anchorRelative: anchor,
    ));

    final father = parents.cast<Person?>().firstWhere(
          (p) => p?.gender.toLowerCase() == 'male',
          orElse: () => null,
        );
    final mother = parents.cast<Person?>().firstWhere(
          (p) => p?.gender.toLowerCase() == 'female',
          orElse: () => null,
        );

    if (father != null) {
      suggestions.add(SmartRelationSuggestion(
        label: '+ Bua',
        relationType: 'sibling',
        gender: 'female',
        anchorRelative: father,
      ));
      suggestions.add(SmartRelationSuggestion(
        label: '+ Uncle (Chacha)',
        relationType: 'sibling',
        gender: 'male',
        anchorRelative: father,
      ));
      suggestions.add(SmartRelationSuggestion(
        label: '+ Dada',
        relationType: 'parent',
        gender: 'male',
        anchorRelative: father,
      ));
      suggestions.add(SmartRelationSuggestion(
        label: '+ Dadi',
        relationType: 'parent',
        gender: 'female',
        anchorRelative: father,
      ));
    }

    if (mother != null) {
      suggestions.add(SmartRelationSuggestion(
        label: '+ Uncle (Mama)',
        relationType: 'sibling',
        gender: 'male',
        anchorRelative: mother,
      ));
      suggestions.add(SmartRelationSuggestion(
        label: '+ Mausi',
        relationType: 'sibling',
        gender: 'female',
        anchorRelative: mother,
      ));
    }

    return suggestions;
  }
}
