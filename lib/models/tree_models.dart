class FamilyTree {
  final String id;
  final String name;
  final String? description;
  final String inviteCode;

  FamilyTree({
    required this.id,
    required this.name,
    this.description,
    required this.inviteCode,
  });

  factory FamilyTree.fromJson(Map<String, dynamic> json) => FamilyTree(
        id: json['id'],
        name: json['name'],
        description: json['description'],
        inviteCode: json['invite_code'],
      );
}

class Person {
  final String id;
  final String treeId;
  final String firstName;
  final String lastName;
  final String? maidenName;
  final String? gender;
  final DateTime? birthDate;
  final DateTime? deathDate;
  final String? birthPlace;
  final String? bio;
  final String? photoUrl;
  final int generationLevel;

  Person({
    required this.id,
    required this.treeId,
    required this.firstName,
    required this.lastName,
    this.maidenName,
    this.gender,
    this.birthDate,
    this.deathDate,
    this.birthPlace,
    this.bio,
    this.photoUrl,
    this.generationLevel = 0,
  });

  String get fullName => '$firstName $lastName';

  String get lifespan {
    final b = birthDate?.year.toString() ?? '?';
    if (deathDate != null) return '$b – ${deathDate!.year}';
    return birthDate != null ? 'b. $b' : '';
  }

  factory Person.fromJson(Map<String, dynamic> json) => Person(
        id: json['id'],
        treeId: json['tree_id'],
        firstName: json['first_name'],
        lastName: json['last_name'],
        maidenName: json['maiden_name'],
        gender: json['gender'],
        birthDate: json['birth_date'] != null
            ? DateTime.tryParse(json['birth_date'])
            : null,
        deathDate: json['death_date'] != null
            ? DateTime.tryParse(json['death_date'])
            : null,
        birthPlace: json['birth_place'],
        bio: json['bio'],
        photoUrl: json['photo_url'],
        generationLevel: json['generation_level'] ?? 0,
      );
}

class TreeRelationship {
  final String id;
  final String personAId;
  final String personBId;
  final String relationType;

  TreeRelationship({
    required this.id,
    required this.personAId,
    required this.personBId,
    required this.relationType,
  });

  factory TreeRelationship.fromJson(Map<String, dynamic> json) =>
      TreeRelationship(
        id: json['id'],
        personAId: json['person_a_id'],
        personBId: json['person_b_id'],
        relationType: json['relation_type'],
      );
}
