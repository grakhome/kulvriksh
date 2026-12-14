class FamilyTree {
  final String id;
  final String name;
  final String primarySurname;
  final String creatorName;
  final String inviteCode;

  FamilyTree({
    required this.id,
    required this.name,
    required this.primarySurname,
    required this.creatorName,
    required this.inviteCode,
  });

  factory FamilyTree.fromJson(Map<String, dynamic> json) {
    return FamilyTree(
      id: json['id'] ?? '',
      name: json['name'] ?? 'Family Tree',
      primarySurname: json['primary_surname'] ?? '',
      creatorName: json['creator_name'] ?? '',
      inviteCode: json['invite_code'] ?? '',
    );
  }
}

class Person {
  final String id;
  final String treeId;
  final String firstName;
  final String lastName;
  final String? maidenName;
  final String? birthPlace;
  final String? bio;
  final String? photoUrl;
  final String gender;
  final int generationLevel;

  Person({
    required this.id,
    required this.treeId,
    required this.firstName,
    required this.lastName,
    this.maidenName,
    this.birthPlace,
    this.bio,
    this.photoUrl,
    this.gender = 'male',
    required this.generationLevel,
  });

  String get fullName => '$firstName $lastName'.trim();

  String get lifespan => '';

  factory Person.fromJson(Map<String, dynamic> json) {
    return Person(
      id: json['id'] ?? '',
      treeId: json['tree_id'] ?? '',
      firstName: json['first_name'] ?? '',
      lastName: json['last_name'] ?? '',
      maidenName: json['maiden_name'],
      birthPlace: json['birth_place'],
      bio: json['bio'],
      photoUrl: json['photo_url'],
      gender: (json['gender'] ?? 'male').toString(),
      generationLevel: json['generation_level'] ?? 0,
    );
  }
}

class TreeRelationship {
  final String id;
  final String treeId;
  final String personAId;
  final String personBId;
  final String relationType;

  TreeRelationship({
    required this.id,
    required this.treeId,
    required this.personAId,
    required this.personBId,
    required this.relationType,
  });

  factory TreeRelationship.fromJson(Map<String, dynamic> json) {
    return TreeRelationship(
      id: json['id'] ?? '',
      treeId: json['tree_id'] ?? '',
      personAId: json['person_a_id'] ?? '',
      personBId: json['person_b_id'] ?? '',
      relationType: json['relation_type'] ?? 'parent_child',
    );
  }
}
