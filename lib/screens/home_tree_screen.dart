import 'dart:math' as math;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../models/tree_models.dart';
import '../services/indian_relation_service.dart';
import '../services/photo_service.dart';
import '../services/print_service.dart';
import '../widgets/tree_canvas_painter.dart';

class HomeTreeScreen extends StatefulWidget {
  const HomeTreeScreen({super.key});

  @override
  State<HomeTreeScreen> createState() => _HomeTreeScreenState();
}

class _HomeTreeScreenState extends State<HomeTreeScreen> {
  List<FamilyTree> _trees = [];
  FamilyTree? _activeTree;
  List<Person> _people = [];
  List<TreeRelationship> _relationships = [];
  List<dynamic> _pendingRequests = [];
  Person? _selectedPerson;
  bool _loading = true;
  bool _showRelations = true;

  @override
  void initState() {
    super.initState();
    _loadTrees();
  }

  Future<void> _loadTrees() async {
    setState(() => _loading = true);
    try {
      final res = await supabase.from('family_trees').select();
      final trees = (res as List).map((e) => FamilyTree.fromJson(e)).toList();
      setState(() {
        _trees = trees;
        if (trees.isNotEmpty) {
          _activeTree = _activeTree != null &&
                  trees.any((t) => t.id == _activeTree!.id)
              ? trees.firstWhere((t) => t.id == _activeTree!.id)
              : trees.first;
        } else {
          _activeTree = null;
        }
      });
      if (_activeTree != null) {
        await _loadTreeData(_activeTree!.id);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading trees: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadTreeData(String treeId) async {
    try {
      final pRes = await supabase
          .from('people')
          .select()
          .eq('tree_id', treeId)
          .order('generation_level', ascending: true)
          .order('created_at', ascending: true);
      final rRes = await supabase
          .from('relationships')
          .select()
          .eq('tree_id', treeId);
      final reqRes = await supabase
          .from('join_requests')
          .select()
          .eq('tree_id', treeId)
          .eq('status', 'pending');

      final loadedPeople =
          (pRes as List).map((e) => Person.fromJson(e)).toList();

      setState(() {
        _people = loadedPeople;
        _relationships =
            (rRes as List).map((e) => TreeRelationship.fromJson(e)).toList();
        _pendingRequests = reqRes as List;

        if (loadedPeople.isEmpty) {
          _selectedPerson = null;
        } else if (_selectedPerson != null &&
            loadedPeople.any((p) => p.id == _selectedPerson!.id)) {
          _selectedPerson =
              loadedPeople.firstWhere((p) => p.id == _selectedPerson!.id);
        } else {
          _selectedPerson = loadedPeople.first;
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading tree members: $e')),
        );
      }
    }
  }

  Future<void> _insertRelationshipIfMissing({
    required String treeId,
    required String personAId,
    required String personBId,
    required String relationType,
  }) async {
    if (personAId == personBId) return;

    final alreadyExists = _relationships.any((r) {
      if (relationType == 'spouse') {
        return r.relationType == 'spouse' &&
            ((r.personAId == personAId && r.personBId == personBId) ||
                (r.personAId == personBId && r.personBId == personAId));
      }
      return r.relationType != 'spouse' &&
          r.personAId == personAId &&
          r.personBId == personBId;
    });

    if (alreadyExists) return;

    await supabase.from('relationships').insert({
      'tree_id': treeId,
      'person_a_id': personAId,
      'person_b_id': personBId,
      'relation_type': relationType,
    });

    _relationships.add(TreeRelationship(
      id: '${personAId}_${personBId}_$relationType',
      treeId: treeId,
      personAId: personAId,
      personBId: personBId,
      relationType: relationType,
    ));
  }

  Future<void> _connectMemberToRelative({
    required String treeId,
    required String targetPersonId,
    required Person relative,
    required String relationType,
  }) async {
    if (relationType == 'parent') {
      await _insertRelationshipIfMissing(
        treeId: treeId,
        personAId: targetPersonId,
        personBId: relative.id,
        relationType: 'parent_child',
      );

      final existingParentIds = _relationships
          .where((r) =>
              r.relationType != 'spouse' &&
              r.personBId == relative.id &&
              r.personAId != targetPersonId)
          .map((r) => r.personAId)
          .toSet();

      for (final otherParentId in existingParentIds) {
        await _insertRelationshipIfMissing(
          treeId: treeId,
          personAId: otherParentId,
          personBId: targetPersonId,
          relationType: 'spouse',
        );

        final allSiblings = _relationships
            .where((r) =>
                r.relationType != 'spouse' && r.personAId == otherParentId)
            .map((r) => r.personBId)
            .toSet();

        for (final sibId in allSiblings) {
          await _insertRelationshipIfMissing(
            treeId: treeId,
            personAId: targetPersonId,
            personBId: sibId,
            relationType: 'parent_child',
          );
        }
      }
    } else if (relationType == 'spouse') {
      await _insertRelationshipIfMissing(
        treeId: treeId,
        personAId: relative.id,
        personBId: targetPersonId,
        relationType: 'spouse',
      );

      final existingChildren = _relationships
          .where(
              (r) => r.relationType != 'spouse' && r.personAId == relative.id)
          .map((r) => r.personBId)
          .toSet();

      for (final childId in existingChildren) {
        await _insertRelationshipIfMissing(
          treeId: treeId,
          personAId: targetPersonId,
          personBId: childId,
          relationType: 'parent_child',
        );
      }
    } else if (relationType == 'child') {
      await _insertRelationshipIfMissing(
        treeId: treeId,
        personAId: relative.id,
        personBId: targetPersonId,
        relationType: 'parent_child',
      );

      final spouses = _relationships
          .where((r) =>
              r.relationType == 'spouse' &&
              (r.personAId == relative.id || r.personBId == relative.id))
          .map((r) => r.personAId == relative.id ? r.personBId : r.personAId)
          .toSet();

      for (final spouseId in spouses) {
        await _insertRelationshipIfMissing(
          treeId: treeId,
          personAId: spouseId,
          personBId: targetPersonId,
          relationType: 'parent_child',
        );
      }
    } else if (relationType == 'sibling') {
      final existingParents = _relationships
          .where(
              (r) => r.relationType != 'spouse' && r.personBId == relative.id)
          .map((r) => r.personAId)
          .toSet();

      if (existingParents.isNotEmpty) {
        for (final parentId in existingParents) {
          await _insertRelationshipIfMissing(
            treeId: treeId,
            personAId: parentId,
            personBId: targetPersonId,
            relationType: 'parent_child',
          );
        }
      } else {
        final autoElder = await supabase
            .from('people')
            .insert({
              'tree_id': treeId,
              'first_name': 'Elder',
              'last_name': relative.lastName,
              'gender': 'male',
              'generation_level': relative.generationLevel - 1,
              'created_by': supabase.auth.currentUser!.id,
            })
            .select()
            .single();
        final sharedParentId = autoElder['id'];
        await _insertRelationshipIfMissing(
          treeId: treeId,
          personAId: sharedParentId,
          personBId: relative.id,
          relationType: 'parent_child',
        );
        await _insertRelationshipIfMissing(
          treeId: treeId,
          personAId: sharedParentId,
          personBId: targetPersonId,
          relationType: 'parent_child',
        );
      }
    }
  }

  Future<void> _repairAllNuclearFamilyLinks() async {
    if (_activeTree == null) return;
    final treeId = _activeTree!.id;
    int addedCount = 0;

    final Map<String, Set<String>> parentsOf = {};
    final Map<String, Set<String>> childrenOf = {};
    final Map<String, Set<String>> spousesOf = {};

    for (final r in _relationships) {
      if (r.relationType == 'spouse') {
        spousesOf.putIfAbsent(r.personAId, () => {}).add(r.personBId);
        spousesOf.putIfAbsent(r.personBId, () => {}).add(r.personAId);
      } else {
        childrenOf.putIfAbsent(r.personAId, () => {}).add(r.personBId);
        parentsOf.putIfAbsent(r.personBId, () => {}).add(r.personAId);
      }
    }

    for (final entry in parentsOf.entries) {
      final pList = entry.value.toList();
      if (pList.length == 2) {
        final before = _relationships.length;
        await _insertRelationshipIfMissing(
          treeId: treeId,
          personAId: pList[0],
          personBId: pList[1],
          relationType: 'spouse',
        );
        if (_relationships.length > before) {
          addedCount++;
          spousesOf.putIfAbsent(pList[0], () => {}).add(pList[1]);
          spousesOf.putIfAbsent(pList[1], () => {}).add(pList[0]);
        }
      }
    }

    for (final entry in spousesOf.entries) {
      final personA = entry.key;
      for (final personB in entry.value) {
        for (final childId in childrenOf[personA] ?? <String>{}) {
          final before = _relationships.length;
          await _insertRelationshipIfMissing(
            treeId: treeId,
            personAId: personB,
            personBId: childId,
            relationType: 'parent_child',
          );
          if (_relationships.length > before) addedCount++;
        }
      }
    }

    await _loadTreeData(treeId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            addedCount > 0
                ? 'Connected $addedCount missing parent/spouse/sibling links!'
                : 'All family branches and siblings are already synced.',
          ),
        ),
      );
    }
  }

  Future<void> _showAccountSheet() async {
    final email = supabase.auth.currentUser?.email ?? 'Signed in user';
    await showCupertinoModalPopup(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: const Text('Account & Privacy'),
        message: Text(email),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () async {
              Navigator.pop(ctx);
              await supabase.auth.signOut();
            },
            child: const Text('Sign Out'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              _confirmDeleteAccount();
            },
            child: const Text('Delete Account & All Data'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Delete Account?'),
        content: const Text(
          'This permanently deletes your login and any family trees you created. This action cannot be undone.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await supabase.rpc('delete_own_account');
        await supabase.auth.signOut();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error deleting account: $e')),
          );
        }
      }
    }
  }

  Future<void> _showCreateOrJoinTreeDialog() async {
    final surnameSearchCtrl = TextEditingController();
    final treeNameCtrl = TextEditingController();
    final primarySurnameCtrl = TextEditingController();
    final creatorNameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();

    List<dynamic> matchingTrees = [];
    bool searching = false;
    bool creating = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Join or Start a Family Tree',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                const Text(
                  '1. Find Existing Family Tree by Surname',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: surnameSearchCtrl,
                        decoration: const InputDecoration(
                          hintText: 'Enter surname (e.g. Grak, Sharma, Patel)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CupertinoButton.filled(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      onPressed: searching
                          ? null
                          : () async {
                              if (surnameSearchCtrl.text.trim().isEmpty) return;
                              setModalState(() => searching = true);
                              try {
                                final res = await supabase.rpc(
                                  'search_trees_by_surname',
                                  params: {
                                    'search_surname':
                                        surnameSearchCtrl.text.trim()
                                  },
                                );
                                setModalState(() {
                                  matchingTrees = res as List;
                                });
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Search error: $e')),
                                  );
                                }
                              } finally {
                                setModalState(() => searching = false);
                              }
                            },
                      child: const Text('Search'),
                    ),
                  ],
                ),
                if (matchingTrees.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ...matchingTrees.map((t) => Card(
                        color: const Color(0xFF0F766E).withValues(alpha: 0.08),
                        child: ListTile(
                          title: Text(t['name'] ?? 'Family Tree',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                              'Started by ${t['creator_name'] ?? 'Admin'} • ${t['member_count']} members'),
                          trailing: TextButton(
                            onPressed: () async {
                              try {
                                final user = supabase.auth.currentUser!;
                                await supabase.from('join_requests').upsert({
                                  'tree_id': t['id'],
                                  'user_id': user.id,
                                  'requester_name':
                                      user.email?.split('@').first ??
                                          'Relative',
                                  'requester_email': user.email,
                                });
                                if (ctx.mounted) Navigator.pop(ctx);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          'Join request sent! Once approved, you can add your family branch.'),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                        content: Text('Request failed: $e')),
                                  );
                                }
                              }
                            },
                            child: const Text('Request Join'),
                          ),
                        ),
                      )),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(),
                ),
                const Text(
                  '2. Have an 8-Character Invite Code?',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          hintText: 'Enter code (instant access)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CupertinoButton(
                      color: CupertinoColors.systemGrey5,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      onPressed: () async {
                        if (codeCtrl.text.trim().isEmpty) return;
                        try {
                          await supabase.rpc(
                            'join_tree_by_code',
                            params: {'code': codeCtrl.text.trim()},
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _loadTrees();
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Invalid code: $e')),
                            );
                          }
                        }
                      },
                      child: const Text('Join',
                          style: TextStyle(color: Colors.black87)),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(),
                ),
                const Text(
                  '3. Start a Brand New Family Tree',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: primarySurnameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Family Surname (so relatives can find you)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: treeNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tree Title (e.g. Grak Parivaar)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: creatorNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Your Full Name',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                CupertinoButton.filled(
                  onPressed: creating
                      ? null
                      : () async {
                          if (treeNameCtrl.text.trim().isEmpty ||
                              primarySurnameCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Please enter both Surname and Tree Title.')),
                            );
                            return;
                          }
                          setModalState(() => creating = true);
                          try {
                            final userId = supabase.auth.currentUser!.id;
                            final inserted = await supabase
                                .from('family_trees')
                                .insert({
                                  'name': treeNameCtrl.text.trim(),
                                  'primary_surname':
                                      primarySurnameCtrl.text.trim(),
                                  'creator_name':
                                      creatorNameCtrl.text.trim().isEmpty
                                          ? supabase.auth.currentUser!.email
                                          : creatorNameCtrl.text.trim(),
                                  'created_by': userId,
                                })
                                .select()
                                .single();
                            await supabase.from('tree_members').insert({
                              'tree_id': inserted['id'],
                              'user_id': userId,
                              'role': 'admin',
                            });
                            if (ctx.mounted) Navigator.pop(ctx);
                            await _loadTrees();
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text('Could not create tree: $e')),
                              );
                            }
                          } finally {
                            if (ctx.mounted) {
                              setModalState(() => creating = false);
                            }
                          }
                        },
                  child: creating
                      ? const CupertinoActivityIndicator(color: Colors.white)
                      : const Text('Create Family Tree'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showPersonFormSheet({
    Person? existingPerson,
    Person? relative,
    String? relationType,
    String? presetGender,
    String? customTitle,
  }) async {
    if (_activeTree == null) return;
    final firstCtrl =
        TextEditingController(text: existingPerson?.firstName ?? '');
    final lastCtrl = TextEditingController(
        text: existingPerson?.lastName ??
            relative?.lastName ??
            _activeTree!.primarySurname);
    final maidenCtrl =
        TextEditingController(text: existingPerson?.maidenName ?? '');
    final placeCtrl =
        TextEditingController(text: existingPerson?.birthPlace ?? '');
    final bioCtrl = TextEditingController(text: existingPerson?.bio ?? '');

    String gender = existingPerson?.gender ??
        presetGender ??
        (relationType == 'spouse' && relative != null
            ? (relative.gender == 'male' ? 'female' : 'male')
            : 'male');
    String? photoUrl = existingPerson?.photoUrl;
    String? selectedExistingPersonId;
    bool uploadingPhoto = false;
    bool saving = false;

    int gen = existingPerson?.generationLevel ?? relative?.generationLevel ?? 0;
    if (existingPerson == null) {
      if (relationType == 'parent') gen -= 1;
      if (relationType == 'child') gen += 1;
    }

    final List<Person> linkableCandidates =
        (existingPerson == null && relative != null && relationType != null)
            ? _people.where((p) => p.id != relative.id).toList()
            : <Person>[];

    String relationHeading() {
      if (customTitle != null) return customTitle;
      if (existingPerson != null) return 'Edit ${existingPerson.fullName}';
      if (relative == null) return 'Add Family Member';
      if (relationType == 'parent') {
        return gender == 'male'
            ? 'Add Papa (Father) of ${relative.firstName}'
            : 'Add Maa (Mother) of ${relative.firstName}';
      }
      if (relationType == 'spouse') {
        return gender == 'male'
            ? 'Add Pati (Husband) of ${relative.firstName}'
            : 'Add Patni (Wife) of ${relative.firstName}';
      }
      if (relationType == 'sibling') {
        return gender == 'male'
            ? 'Add Brother of ${relative.firstName}'
            : 'Add Sister of ${relative.firstName}';
      }
      return gender == 'male'
          ? 'Add Beta (Son) of ${relative.firstName}'
          : 'Add Beti (Daughter) of ${relative.firstName}';
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  relationHeading(),
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                if (linkableCandidates.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    value: selectedExistingPersonId,
                    decoration: const InputDecoration(
                      labelText: 'Select Existing Person or Create New',
                      prefixIcon: Icon(CupertinoIcons.person_2,
                          color: Color(0xFF0F766E)),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('+ Create a New Person',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      ...linkableCandidates.map((p) => DropdownMenuItem<String?>(
                            value: p.id,
                            child: Text(
                              'Link existing: ${p.fullName} (${p.gender == 'female' ? 'F' : 'M'})',
                            ),
                          )),
                    ],
                    onChanged: (val) {
                      setModalState(() {
                        selectedExistingPersonId = val;
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                ],
                if (selectedExistingPersonId == null) ...[
                  CupertinoSlidingSegmentedControl<String>(
                    groupValue: gender,
                    children: const {
                      'male': Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Male (पुरुष)',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      'female': Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Female (महिला)',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    },
                    onValueChanged: (val) {
                      if (val != null) setModalState(() => gender = val);
                    },
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: GestureDetector(
                      onTap: uploadingPhoto
                          ? null
                          : () async {
                              setModalState(() => uploadingPhoto = true);
                              final url =
                                  await PhotoService.pickAndUploadPortrait(
                                      _activeTree!.id);
                              setModalState(() {
                                if (url != null) photoUrl = url;
                                uploadingPhoto = false;
                              });
                            },
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          CircleAvatar(
                            radius: 36,
                            backgroundColor:
                                const Color(0xFF0F766E).withValues(alpha: 0.12),
                            backgroundImage: photoUrl != null
                                ? NetworkImage(photoUrl!)
                                : null,
                            child: uploadingPhoto
                                ? const CupertinoActivityIndicator()
                                : photoUrl == null
                                    ? const Icon(CupertinoIcons.camera_fill,
                                        size: 24, color: Color(0xFF0F766E))
                                    : null,
                          ),
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: const BoxDecoration(
                              color: Color(0xFF0F766E),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(CupertinoIcons.pencil,
                                size: 12, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: firstCtrl,
                          autofocus: true,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'First Name',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: lastCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Surname',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: placeCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Village / City (Pind)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      if (gender == 'female') ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: maidenCtrl,
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Maiden Surname',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: bioCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Notes / Occupation (optional)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                CupertinoButton.filled(
                  onPressed: saving
                      ? null
                      : () async {
                          if (selectedExistingPersonId == null &&
                              firstCtrl.text.trim().isEmpty) {
                            return;
                          }
                          setModalState(() => saving = true);
                          try {
                            final treeId = _activeTree!.id;
                            if (existingPerson != null) {
                              await supabase.from('people').update({
                                'first_name': firstCtrl.text.trim(),
                                'last_name': lastCtrl.text.trim(),
                                'maiden_name': maidenCtrl.text.trim(),
                                'birth_place': placeCtrl.text.trim(),
                                'bio': bioCtrl.text.trim(),
                                'photo_url': photoUrl,
                                'gender': gender,
                              }).eq('id', existingPerson.id);
                            } else if (selectedExistingPersonId != null &&
                                relative != null &&
                                relationType != null) {
                              await _connectMemberToRelative(
                                treeId: treeId,
                                targetPersonId: selectedExistingPersonId!,
                                relative: relative,
                                relationType: relationType,
                              );
                            } else {
                              final newPerson = await supabase
                                  .from('people')
                                  .insert({
                                    'tree_id': treeId,
                                    'first_name': firstCtrl.text.trim(),
                                    'last_name': lastCtrl.text.trim(),
                                    'maiden_name': maidenCtrl.text.trim(),
                                    'birth_place': placeCtrl.text.trim(),
                                    'bio': bioCtrl.text.trim(),
                                    'photo_url': photoUrl,
                                    'gender': gender,
                                    'generation_level': gen,
                                    'created_by':
                                        supabase.auth.currentUser!.id,
                                  })
                                  .select()
                                  .single();

                              if (relative != null && relationType != null) {
                                await _connectMemberToRelative(
                                  treeId: treeId,
                                  targetPersonId: newPerson['id'],
                                  relative: relative,
                                  relationType: relationType,
                                );
                              }
                            }

                            if (ctx.mounted) Navigator.pop(ctx);
                            await _loadTreeData(treeId);
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text('Error saving member: $e')),
                              );
                            }
                          } finally {
                            if (ctx.mounted) {
                              setModalState(() => saving = false);
                            }
                          }
                        },
                  child: saving
                      ? const CupertinoActivityIndicator(color: Colors.white)
                      : Text(existingPerson != null
                          ? 'Update Member'
                          : selectedExistingPersonId != null
                              ? 'Link Selected Person'
                              : 'Save to Parivaar'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showPersonMoreMenu(Person person) {
    showCupertinoModalPopup(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(person.fullName),
        message: Text(
          [
            if (person.maidenName != null && person.maidenName!.isNotEmpty)
              'née ${person.maidenName}',
            if (person.birthPlace != null && person.birthPlace!.isNotEmpty)
              '📍 ${person.birthPlace!}',
            if (person.bio != null && person.bio!.isNotEmpty) person.bio!,
          ].join('\n'),
        ),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _showPersonFormSheet(existingPerson: person);
            },
            child: const Text('Edit Profile & Photo'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () async {
              Navigator.pop(ctx);
              await supabase.from('people').delete().eq('id', person.id);
              await _loadTreeData(_activeTree!.id);
            },
            child: const Text('Remove from Tree'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F4EE),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F3D3E),
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(CupertinoIcons.folder_badge_plus),
          tooltip: 'Find / Create / Join Tree',
          onPressed: _showCreateOrJoinTreeDialog,
        ),
        title: _trees.isEmpty
            ? const Text('KulVriksh • कुलवृक्ष')
            : DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  dropdownColor: const Color(0xFF0F3D3E),
                  iconEnabledColor: Colors.white,
                  value: _activeTree?.id,
                  items: _trees
                      .map((t) => DropdownMenuItem(
                            value: t.id,
                            child: Text(
                              t.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ))
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    setState(() {
                      _activeTree = _trees.firstWhere((t) => t.id == id);
                      _selectedPerson = null;
                    });
                    _loadTreeData(id);
                  },
                ),
              ),
        actions: [
          if (_activeTree != null)
            IconButton(
              icon: const Icon(CupertinoIcons.link),
              tooltip: 'Auto-Link Spouses, Parents & Siblings',
              onPressed: _repairAllNuclearFamilyLinks,
            ),
          if (_activeTree != null)
            IconButton(
              icon: Icon(
                _showRelations
                    ? CupertinoIcons.tag_fill
                    : CupertinoIcons.tag,
                color: _showRelations ? const Color(0xFFFBBF24) : Colors.white70,
              ),
              tooltip: _showRelations
                  ? 'Hide Relation Labels (Rishte)'
                  : 'Show Relation Labels (Rishte)',
              onPressed: () {
                setState(() {
                  _showRelations = !_showRelations;
                });
              },
            ),
          if (_activeTree != null)
            IconButton(
              icon: const Icon(CupertinoIcons.printer),
              tooltip: 'Print or Export PDF',
              onPressed: () => TreePrintService.openPrintPreview(
                context,
                tree: _activeTree!,
                people: _people,
                relationships: _relationships,
              ),
            ),
          if (_activeTree != null)
            IconButton(
              icon: const Icon(CupertinoIcons.person_add),
              tooltip: 'Share Invite Code',
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(text: _activeTree!.inviteCode),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Invite code ${_activeTree!.inviteCode} copied! Share with family.',
                    ),
                  ),
                );
              },
            ),
          IconButton(
            icon: const Icon(CupertinoIcons.person_crop_circle),
            tooltip: 'Account & Privacy',
            onPressed: _showAccountSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_pendingRequests.isNotEmpty)
            Container(
              color: const Color(0xFFD97706).withValues(alpha: 0.14),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.person_2_fill,
                      color: Color(0xFFB45309)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${_pendingRequests.first['requester_name']} requested to join this family tree.',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await supabase.rpc('approve_join_request',
                          params: {'req_id': _pendingRequests.first['id']});
                      if (_activeTree != null) {
                        await _loadTreeData(_activeTree!.id);
                      }
                    },
                    child: const Text('Approve',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CupertinoActivityIndicator())
                : _activeTree == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(CupertinoIcons.tree,
                                  size: 64, color: Color(0xFF0F766E)),
                              const SizedBox(height: 12),
                              const Text(
                                'Welcome to KulVriksh • कुलवृक्ष',
                                style: TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'Search by your family surname to join an existing tree and add your branch, or start a new family tree.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 20),
                              CupertinoButton.filled(
                                onPressed: _showCreateOrJoinTreeDialog,
                                child: const Text('Find or Start Tree'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _buildInteractiveTreeCanvas(),
          ),
          if (_activeTree != null && _selectedPerson != null)
            _buildSmartSuggestionBar(_selectedPerson!),
        ],
      ),
    );
  }

  Widget _buildSmartSuggestionBar(Person selected) {
    final smartSuggestions = IndianRelationService.getSmartSuggestions(
      anchor: selected,
      allPeople: _people,
      relationships: _relationships,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(CupertinoIcons.sparkles,
                    size: 16, color: Color(0xFFD97706)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _showRelations
                        ? 'Viewing Rishte from ${selected.fullName} • Tap a relation to grow branch:'
                        : 'Selected: ${selected.fullName} • Tap a relation to grow branch:',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      color: Color(0xFF0F3D3E),
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _showRelations = !_showRelations;
                    });
                  },
                  icon: Icon(
                    _showRelations
                        ? CupertinoIcons.eye_slash
                        : CupertinoIcons.eye,
                    size: 15,
                    color: const Color(0xFF0F766E),
                  ),
                  label: Text(
                    _showRelations ? 'Hide Rishte' : 'Show Rishte',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(CupertinoIcons.ellipsis_circle,
                      size: 20, color: Color(0xFF0F766E)),
                  tooltip: 'Edit or Delete',
                  onPressed: () => _showPersonMoreMenu(selected),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ...smartSuggestions.map((s) {
                    final isFemale = s.gender == 'female';
                    final color = isFemale
                        ? const Color(0xFFB45309)
                        : const Color(0xFF0F766E);
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        onTap: () => _showPersonFormSheet(
                          relative: s.anchorRelative,
                          relationType: s.relationType,
                          presetGender: s.gender,
                          customTitle:
                              'Add ${s.label.replaceFirst('+ ', '')} of ${selected.firstName}',
                        ),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 13, vertical: 7),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: color.withValues(alpha: 0.35)),
                          ),
                          child: Text(
                            s.label,
                            style: TextStyle(
                              color: color,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                  InkWell(
                    onTap: () =>
                        _showPersonFormSheet(existingPerson: selected),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Text(
                        'Edit ${selected.firstName}',
                        style: TextStyle(
                          color: Colors.grey.shade800,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Organizes each generation so Husband & Wife sit side-by-side as a nuclear unit,
  /// grouped with their shared parents/siblings to prevent tangled lines.
  List<List<Person>> _buildFamilyUnitRows({
    required List<int> sortedLevels,
    required Map<int, List<Person>> generations,
  }) {
    final Map<String, Person> byId = {for (final p in _people) p.id: p};
    final Map<String, String> spouseOf = {};
    final Map<String, List<String>> parentsOf = {};

    for (final r in _relationships) {
      if (r.relationType == 'spouse') {
        spouseOf[r.personAId] = r.personBId;
        spouseOf[r.personBId] = r.personAId;
      } else {
        parentsOf.putIfAbsent(r.personBId, () => []).add(r.personAId);
      }
    }

    // Track horizontal order index of previous row so children sit directly beneath their parents
    final Map<String, double> parentOrderScore = {};
    final List<List<Person>> orderedRows = [];

    for (int rowIdx = 0; rowIdx < sortedLevels.length; rowIdx++) {
      final level = sortedLevels[rowIdx];
      final rowPeople = List<Person>.from(generations[level]!);

      // Sort people in this generation by their parents' X-position from the row above
      rowPeople.sort((a, b) {
        double scoreA = _familyAnchorScore(a, spouseOf, parentsOf, parentOrderScore);
        double scoreB = _familyAnchorScore(b, spouseOf, parentsOf, parentOrderScore);
        return scoreA.compareTo(scoreB);
      });

      final Set<String> placed = {};
      final List<Person> orderedRow = [];

      for (final person in rowPeople) {
        if (placed.contains(person.id)) continue;

        final partnerId = spouseOf[person.id];
        final partner = partnerId != null ? byId[partnerId] : null;

        if (partner != null &&
            !placed.contains(partner.id) &&
            partner.generationLevel == level) {
          // Place Husband on left, Wife on right
          final isPersonFemale = person.gender.toLowerCase() == 'female';
          final leftPartner = isPersonFemale ? partner : person;
          final rightPartner = isPersonFemale ? person : partner;

          orderedRow.add(leftPartner);
          orderedRow.add(rightPartner);
          placed.add(leftPartner.id);
          placed.add(rightPartner.id);
        } else {
          orderedRow.add(person);
          placed.add(person.id);
        }
      }

      for (int i = 0; i < orderedRow.length; i++) {
        parentOrderScore[orderedRow[i].id] = i.toDouble();
      }
      orderedRows.add(orderedRow);
    }

    return orderedRows;
  }

  double _familyAnchorScore(
    Person p,
    Map<String, String> spouseOf,
    Map<String, List<String>> parentsOf,
    Map<String, double> parentOrderScore,
  ) {
    // Check own parents first; if none (e.g. a Patni married into the family), use spouse's parents
    List<String> pIds = parentsOf[p.id] ?? [];
    if (pIds.isEmpty) {
      final partnerId = spouseOf[p.id];
      if (partnerId != null) {
        pIds = parentsOf[partnerId] ?? [];
      }
    }
    if (pIds.isEmpty) return 9999.0;

    double sum = 0;
    int count = 0;
    for (final pid in pIds) {
      if (parentOrderScore.containsKey(pid)) {
        sum += parentOrderScore[pid]!;
        count++;
      }
    }
    return count > 0 ? sum / count : 9999.0;
  }

  Widget _buildInteractiveTreeCanvas() {
    if (_people.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(CupertinoIcons.sparkles,
                  size: 48, color: Color(0xFFD97706)),
              const SizedBox(height: 12),
              const Text(
                'Plant the First Root of Your KulVriksh',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              const Text(
                'Start with yourself, then tap suggested Rishte (+ Papa, + Maa, + Bua, + Beta, + Beti, + Uncle) to auto-build your tree.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              CupertinoButton.filled(
                onPressed: () => _showPersonFormSheet(),
                child: const Text('+ Add First Person'),
              ),
            ],
          ),
        ),
      );
    }

    final Map<int, List<Person>> generations = {};
    for (final p in _people) {
      generations.putIfAbsent(p.generationLevel, () => []).add(p);
    }
    final sortedLevels = generations.keys.toList()..sort();
    final orderedRows = _buildFamilyUnitRows(
      sortedLevels: sortedLevels,
      generations: generations,
    );

    final Map<String, String> spouseOf = {};
    for (final r in _relationships) {
      if (r.relationType == 'spouse') {
        spouseOf[r.personAId] = r.personBId;
        spouseOf[r.personBId] = r.personAId;
      }
    }

    const double cardWidth = 164;
    const double cardHeight = 148;
    const double coupleGap = 14; // Tight gap between Husband & Wife
    const double familyUnitGap = 46; // Wider gap between separate couples/siblings
    const double verticalGap = 84;

    // Precompute exact row widths so couples stay tight and distinct from siblings
    double maxRowWidth = 0;
    final List<double> rowWidths = [];
    for (final rowPeople in orderedRows) {
      double w = 0;
      for (int i = 0; i < rowPeople.length; i++) {
        w += cardWidth;
        if (i < rowPeople.length - 1) {
          final isCouple = spouseOf[rowPeople[i].id] == rowPeople[i + 1].id;
          w += isCouple ? coupleGap : familyUnitGap;
        }
      }
      rowWidths.add(w);
      maxRowWidth = math.max(maxRowWidth, w);
    }

    final double canvasWidth = maxRowWidth + 240;
    final double canvasHeight =
        (orderedRows.length * (cardHeight + verticalGap)) + 220;

    final Map<String, Offset> nodeCenters = {};
    final List<Widget> positionedCards = [];
    final Person anchor = _selectedPerson ?? _people.first;

    for (int rowIdx = 0; rowIdx < orderedRows.length; rowIdx++) {
      final rowPeople = orderedRows[rowIdx];
      final double rowWidth = rowWidths[rowIdx];
      double cursorX = (canvasWidth - rowWidth) / 2;
      final double topY = 80 + rowIdx * (cardHeight + verticalGap);

      positionedCards.add(
        Positioned(
          left: 20,
          top: topY + (cardHeight / 2) - 14,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFF0F3D3E).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Peedhi ${rowIdx + 1}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F3D3E),
              ),
            ),
          ),
        ),
      );

      for (int colIdx = 0; colIdx < rowPeople.length; colIdx++) {
        final person = rowPeople[colIdx];
        final double leftX = cursorX;
        final bool isSelected = person.id == anchor.id;
        final bool isMale = person.gender.toLowerCase() == 'male';

        final String rishtaLabel = _showRelations
            ? IndianRelationService.getRelationLabel(
                anchor: anchor,
                target: person,
                allPeople: _people,
                relationships: _relationships,
              )
            : '';

        nodeCenters[person.id] = Offset(
          leftX + cardWidth / 2,
          topY + cardHeight / 2,
        );

        final Color accentColor = isSelected
            ? const Color(0xFF0F766E)
            : isMale
                ? const Color(0xFF1E40AF)
                : const Color(0xFFB45309);

        positionedCards.add(
          Positioned(
            left: leftX,
            top: topY,
            width: cardWidth,
            height: cardHeight,
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _selectedPerson = person;
                });
              },
              onLongPress: () => _showPersonMoreMenu(person),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isSelected
                        ? [const Color(0xFFECFDF5), Colors.white]
                        : [Colors.white, const Color(0xFFFAF8F5)],
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF0F766E)
                        : accentColor.withValues(alpha: 0.25),
                    width: isSelected ? 2.5 : 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isSelected
                          ? const Color(0xFF0F766E).withValues(alpha: 0.22)
                          : Colors.black.withValues(alpha: 0.06),
                      blurRadius: isSelected ? 18 : 10,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_showRelations && rishtaLabel.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF0F766E)
                              : accentColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          rishtaLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isSelected ? Colors.white : accentColor,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    CircleAvatar(
                      radius: _showRelations ? 26 : 31,
                      backgroundColor: accentColor.withValues(alpha: 0.14),
                      backgroundImage: person.photoUrl != null
                          ? NetworkImage(person.photoUrl!)
                          : null,
                      child: person.photoUrl == null
                          ? Text(
                              person.firstName[0].toUpperCase(),
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: accentColor,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 7),
                    Text(
                      person.fullName,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    if (person.birthPlace != null &&
                        person.birthPlace!.isNotEmpty)
                      Text(
                        person.birthPlace!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

        cursorX += cardWidth;
        if (colIdx < rowPeople.length - 1) {
          final isCouple = spouseOf[person.id] == rowPeople[colIdx + 1].id;
          cursorX += isCouple ? coupleGap : familyUnitGap;
        }
      }
    }

    return InteractiveViewer(
      constrained: false,
      boundaryMargin: const EdgeInsets.all(350),
      minScale: 0.35,
      maxScale: 2.5,
      child: SizedBox(
        width: canvasWidth,
        height: canvasHeight,
        child: Stack(
          children: [
            CustomPaint(
              size: Size(canvasWidth, canvasHeight),
              painter: TreeConnectorPainter(
                nodeCenters: nodeCenters,
                relationships: _relationships,
                lineColor: const Color(0xFF0F766E).withValues(alpha: 0.35),
                spouseColor: const Color(0xFFD97706),
              ),
            ),
            ...positionedCards,
          ],
        ),
      ),
    );
  }
}
