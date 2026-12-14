import '../models/tree_models.dart';

class IndianRelationService {
  /// Returns the Indian relationship label of [target] from the perspective of [anchor].
  static String getRelationLabel({
    required Person anchor,
    required Person target,
    required List<Person> allPeople,
    required List<TreeRelationship> relationships,
  }) {
    if (anchor.id == target.id) return 'Self (स्वयं)';

    final Map<String, Person> byId = {for (final p in allPeople) p.id: p};
    final Map<String, List<String>> parentsOf = {};
    final Map<String, List<String>> childrenOf = {};
    final Map<String, List<String>> spousesOf = {};

    for (final r in relationships) {
      if (r.relationType == 'spouse') {
        spousesOf.putIfAbsent(r.personAId, () => []).add(r.personBId);
        spousesOf.putIfAbsent(r.personBId, () => []).add(r.personAId);
      } else {
        // personA is parent, personB is child
        childrenOf.putIfAbsent(r.personAId, () => []).add(r.personBId);
        parentsOf.putIfAbsent(r.personBId, () => []).add(r.personAId);
      }
    }

    // BFS storing path of step codes: 'P' (parent), 'C' (child), 'S' (spouse)
    final queue = <MapEntry<String, List<String>>>[
      MapEntry(anchor.id, const []),
    ];
    final visited = <String>{anchor.id};

    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      final currId = current.key;
      final path = current.value;

      if (currId == target.id) {
        return _resolvePathToHindi(path, anchor, target, byId, parentsOf);
      }

      if (path.length >= 4) continue; // Keep labels accurate within 4 degrees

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

    return 'Parivaar (Relative)';
  }

  static String _resolvePathToHindi(
    List<String> rawPath,
    Person anchor,
    Person target,
    Map<String, Person> byId,
    Map<String, List<String>> parentsOf,
  ) {
    final steps = rawPath.map((s) => s.split(':')[0]).join('');
    final ids = rawPath.map((s) => s.split(':')[1]).toList();
    final isMale = target.gender.toLowerCase() == 'male';

    Person? stepPerson(int idx) => idx < ids.length ? byId[ids[idx]] : null;

    switch (steps) {
      case 'P':
        return isMale ? 'Pita / Papa' : 'Mata / Maa';
      case 'C':
        return isMale ? 'Beta (Son)' : 'Beti (Daughter)';
      case 'S':
        return isMale ? 'Pati (Husband)' : 'Patni (Wife)';

      // Grandparents (Paternal vs Maternal)
      case 'PP':
        final parent = stepPerson(0);
        final isPaternal = (parent?.gender.toLowerCase() ?? 'male') == 'male';
        if (isPaternal) {
          return isMale ? 'Dada' : 'Dadi';
        } else {
          return isMale ? 'Nana' : 'Nani';
        }

      // Great-Grandparents
      case 'PPP':
        return isMale ? 'Pardada / Parnana' : 'Pardadi / Parnani';

      // Siblings
      case 'PC':
        return isMale ? 'Bhai (Brother)' : 'Behen (Sister)';

      // Sibling's spouse
      case 'PCS':
        return isMale ? 'Jija / Bahnoi' : 'Bhabhi';

      // Spouse's parents (In-laws)
      case 'SP':
        return isMale ? 'Sasur' : 'Saas';

      // Spouse's siblings
      case 'SPC':
        final spouse = stepPerson(0);
        final spouseIsMale = (spouse?.gender.toLowerCase() ?? 'male') == 'male';
        if (spouseIsMale) {
          return isMale ? 'Devar / Jeth' : 'Nanad';
        } else {
          return isMale ? 'Sala' : 'Sali';
        }

      // Child's spouse
      case 'CS':
        return isMale ? 'Damad' : 'Bahu';

      // Grandchildren
      case 'CC':
        final child = stepPerson(0);
        final throughSon = (child?.gender.toLowerCase() ?? 'male') == 'male';
        if (throughSon) {
          return isMale ? 'Pota' : 'Poti';
        } else {
          return isMale ? 'Nati / Dohta' : 'Natin / Dohti';
        }

      // Aunts & Uncles (Paternal: Chacha/Tau/Bua | Maternal: Mama/Mausi)
      case 'PPC':
        final parent = stepPerson(0);
        final isPaternal = (parent?.gender.toLowerCase() ?? 'male') == 'male';
        if (isPaternal) {
          return isMale ? 'Chacha / Tau' : 'Bua';
        } else {
          return isMale ? 'Mama' : 'Mausi';
        }

      // Aunt/Uncle's spouse (Chachi/Tai/Fufa | Mami/Mausa)
      case 'PPCS':
        final parent = stepPerson(0);
        final uncleOrAunt = stepPerson(1);
        final isPaternal = (parent?.gender.toLowerCase() ?? 'male') == 'male';
        final uaIsMale = (uncleOrAunt?.gender.toLowerCase() ?? 'male') == 'male';
        if (isPaternal) {
          return uaIsMale ? 'Chachi / Tai' : 'Fufa';
        } else {
          return uaIsMale ? 'Mami' : 'Mausa';
        }

      // Cousins
      case 'PPCC':
        return isMale ? 'Cousin Bhai' : 'Cousin Behen';

      // Nephews & Nieces
      case 'PCC':
        final sibling = stepPerson(0);
        final sibIsMale = (sibling?.gender.toLowerCase() ?? 'male') == 'male';
        if (sibIsMale) {
          return isMale ? 'Bhatija' : 'Bhatiji';
        } else {
          return isMale ? 'Bhanja' : 'Bhanji';
        }

      default:
        return isMale ? 'Parivaar Member' : 'Parivaar Member';
    }
  }
}
