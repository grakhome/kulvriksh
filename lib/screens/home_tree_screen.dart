import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../models/tree_models.dart';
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
  bool _loading = true;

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

      setState(() {
        _people = (pRes as List).map((e) => Person.fromJson(e)).toList();
        _relationships =
            (rRes as List).map((e) => TreeRelationship.fromJson(e)).toList();
        _pendingRequests = reqRes as List;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading tree members: $e')),
        );
      }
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
                        color: const Color(0xFF007AFF).withValues(alpha: 0.08),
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
  }) async {
    if (_activeTree == null) return;
    final firstCtrl =
        TextEditingController(text: existingPerson?.firstName ?? '');
    final lastCtrl = TextEditingController(
        text: existingPerson?.lastName ?? relative?.lastName ?? '');
    final maidenCtrl =
        TextEditingController(text: existingPerson?.maidenName ?? '');
    final placeCtrl =
        TextEditingController(text: existingPerson?.birthPlace ?? '');
    final bioCtrl = TextEditingController(text: existingPerson?.bio ?? '');
    String? photoUrl = existingPerson?.photoUrl;
    bool uploadingPhoto = false;

    int gen = existingPerson?.generationLevel ?? relative?.generationLevel ?? 0;
    if (existingPerson == null) {
      if (relationType == 'parent') gen -= 1;
      if (relationType == 'child') gen += 1;
    }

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
                Text(
                  existingPerson != null
                      ? 'Edit ${existingPerson.fullName}'
                      : relative == null
                          ? 'Add Family Member'
                          : 'Add ${relationType?.toUpperCase()} of ${relative.firstName}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                Center(
                  child: GestureDetector(
                    onTap: uploadingPhoto
                        ? null
                        : () async {
                            setModalState(() => uploadingPhoto = true);
                            final url = await PhotoService.pickAndUploadPortrait(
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
                          radius: 40,
                          backgroundColor:
                              const Color(0xFF007AFF).withValues(alpha: 0.12),
                          backgroundImage: photoUrl != null
                              ? NetworkImage(photoUrl!)
                              : null,
                          child: uploadingPhoto
                              ? const CupertinoActivityIndicator()
                              : photoUrl == null
                                  ? const Icon(CupertinoIcons.camera_fill,
                                      size: 28, color: Color(0xFF007AFF))
                                  : null,
                        ),
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Color(0xFF007AFF),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(CupertinoIcons.pencil,
                              size: 13, color: Colors.white),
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
                        decoration: const InputDecoration(
                          labelText: 'First Name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: lastCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Last Name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: maidenCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Maiden / Birth Surname (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: placeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Birthplace / Village / City (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bioCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Short Bio / Notes (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                CupertinoButton.filled(
                  onPressed: () async {
                    if (firstCtrl.text.trim().isEmpty) return;
                    try {
                      if (existingPerson != null) {
                        await supabase.from('people').update({
                          'first_name': firstCtrl.text.trim(),
                          'last_name': lastCtrl.text.trim(),
                          'maiden_name': maidenCtrl.text.trim(),
                          'birth_place': placeCtrl.text.trim(),
                          'bio': bioCtrl.text.trim(),
                          'photo_url': photoUrl,
                        }).eq('id', existingPerson.id);
                      } else {
                        final newPerson = await supabase
                            .from('people')
                            .insert({
                              'tree_id': _activeTree!.id,
                              'first_name': firstCtrl.text.trim(),
                              'last_name': lastCtrl.text.trim(),
                              'maiden_name': maidenCtrl.text.trim(),
                              'birth_place': placeCtrl.text.trim(),
                              'bio': bioCtrl.text.trim(),
                              'photo_url': photoUrl,
                              'generation_level': gen,
                              'created_by': supabase.auth.currentUser!.id,
                            })
                            .select()
                            .single();

                        if (relative != null && relationType != null) {
                          await supabase.from('relationships').insert({
                            'tree_id': _activeTree!.id,
                            'person_a_id': relationType == 'parent'
                                ? newPerson['id']
                                : relative.id,
                            'person_b_id': relationType == 'parent'
                                ? relative.id
                                : newPerson['id'],
                            'relation_type': relationType == 'spouse'
                                ? 'spouse'
                                : 'parent_child',
                          });
                        }
                      }

                      if (ctx.mounted) Navigator.pop(ctx);
                      await _loadTreeData(_activeTree!.id);
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Error saving member: $e')),
                        );
                      }
                    }
                  },
                  child: Text(
                      existingPerson != null ? 'Update Member' : 'Save Member'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showPersonActions(Person person) {
    showCupertinoModalPopup(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(person.fullName),
        message: Text(
          [
            if (person.maidenName != null && person.maidenName!.isNotEmpty)
              'née ${person.maidenName}',
            if (person.lifespan.isNotEmpty) person.lifespan,
            if (person.birthPlace != null && person.birthPlace!.isNotEmpty)
              person.birthPlace!,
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
            onPressed: () {
              Navigator.pop(ctx);
              _showPersonFormSheet(relative: person, relationType: 'parent');
            },
            child: const Text('Add Parent'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _showPersonFormSheet(relative: person, relationType: 'spouse');
            },
            child: const Text('Add Spouse / Partner'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _showPersonFormSheet(relative: person, relationType: 'child');
            },
            child: const Text('Add Child'),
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
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(CupertinoIcons.folder_badge_plus),
          tooltip: 'Find / Create / Join Tree',
          onPressed: _showCreateOrJoinTreeDialog,
        ),
        title: _trees.isEmpty
            ? const Text('KulVriksh')
            : DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _activeTree?.id,
                  items: _trees
                      .map((t) => DropdownMenuItem(
                            value: t.id,
                            child: Text(
                              t.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ))
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    setState(() {
                      _activeTree = _trees.firstWhere((t) => t.id == id);
                    });
                    _loadTreeData(id);
                  },
                ),
              ),
        actions: [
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
              color: const Color(0xFF007AFF).withValues(alpha: 0.12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(CupertinoIcons.person_2_fill,
                      color: Color(0xFF007AFF)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${_pendingRequests.first['requester_name']} (${_pendingRequests.first['requester_email']}) requested to join this tree.',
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
                                  size: 56, color: Colors.grey),
                              const SizedBox(height: 12),
                              const Text(
                                'Welcome to KulVriksh',
                                style: TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w600),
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
        ],
      ),
      floatingActionButton: _activeTree == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showPersonFormSheet(),
              icon: const Icon(CupertinoIcons.add),
              label: const Text('Add Person'),
            ),
    );
  }

  Widget _buildInteractiveTreeCanvas() {
    if (_people.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
                'Your tree is empty. Start by adding yourself or an ancestor.'),
            const SizedBox(height: 12),
            CupertinoButton.filled(
              onPressed: () => _showPersonFormSheet(),
              child: const Text('Add First Person'),
            ),
          ],
        ),
      );
    }

    final Map<int, List<Person>> generations = {};
    for (final p in _people) {
      generations.putIfAbsent(p.generationLevel, () => []).add(p);
    }
    final sortedLevels = generations.keys.toList()..sort();

    const double cardWidth = 152;
    const double cardHeight = 136;
    const double horizontalGap = 28;
    const double verticalGap = 72;

    int maxCols = 1;
    for (final level in sortedLevels) {
      if (generations[level]!.length > maxCols) {
        maxCols = generations[level]!.length;
      }
    }

    final double canvasWidth = (maxCols * (cardWidth + horizontalGap)) + 200;
    final double canvasHeight =
        (sortedLevels.length * (cardHeight + verticalGap)) + 200;

    final Map<String, Offset> nodeCenters = {};
    final List<Widget> positionedCards = [];

    for (int rowIdx = 0; rowIdx < sortedLevels.length; rowIdx++) {
      final level = sortedLevels[rowIdx];
      final rowPeople = generations[level]!;
      final double rowWidth =
          rowPeople.length * cardWidth + (rowPeople.length - 1) * horizontalGap;
      final double startX = (canvasWidth - rowWidth) / 2;
      final double topY = 80 + rowIdx * (cardHeight + verticalGap);

      for (int colIdx = 0; colIdx < rowPeople.length; colIdx++) {
        final person = rowPeople[colIdx];
        final double leftX = startX + colIdx * (cardWidth + horizontalGap);

        nodeCenters[person.id] = Offset(
          leftX + cardWidth / 2,
          topY + cardHeight / 2,
        );

        positionedCards.add(
          Positioned(
            left: leftX,
            top: topY,
            width: cardWidth,
            height: cardHeight,
            child: GestureDetector(
              onTap: () => _showPersonActions(person),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor:
                          const Color(0xFF007AFF).withValues(alpha: 0.12),
                      backgroundImage: person.photoUrl != null
                          ? NetworkImage(person.photoUrl!)
                          : null,
                      child: person.photoUrl == null
                          ? Text(
                              person.firstName[0].toUpperCase(),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF007AFF),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      person.fullName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                    if (person.lifespan.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          person.lifespan,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(context).hintColor,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
    }

    return InteractiveViewer(
      constrained: false,
      boundaryMargin: const EdgeInsets.all(300),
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
                lineColor: Theme.of(context).dividerColor,
                spouseColor: const Color(0xFF007AFF),
              ),
            ),
            ...positionedCards,
          ],
        ),
      ),
    );
  }
}
