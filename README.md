# kulvriksh
# KulVriksh • कुलवृक्ष

**KulVriksh** is a collaborative, multi-tenancy family tree and lineage builder for **Web**, **Android**, and **iOS**. Built with Flutter and Supabase, it lets families preserve their heritage across generations, connect branches by surname or invite code, upload portraits, export printable vector PDF charts, and view authentic Indian kinship relations (*Rishte*) dynamically from any selected family member.

🌐 **Live Web App:** [https://grakhome.github.io/kulvriksh/](https://grakhome.github.io/kulvriksh/)  
🔒 **Privacy Policy:** [https://grakhome.github.io/kulvriksh/privacy.html](https://grakhome.github.io/kulvriksh/privacy.html)

---

## Key Features

* **Interactive Banyan Tree Canvas:** Smooth zoom and pan (`InteractiveViewer`) with Bezier-connected generational tiers (*Peedhi*), gender-accented cards, and portrait avatars.
* **Dynamic Indian Kinship (*Rishte*) Engine:** Tap any family member on the canvas to recalculate relationships across the entire tree from their perspective—supporting *Papa, Maa, Beta, Beti, Pati, Patni, Dada, Dadi, Nana, Nani, Bua, Uncle (Chacha / Mama), Aunt (Chachi / Mami), Mausi, Fufa, Mausa, Bhai, Behen, Bhabhi, Jija, Bahu, Damad, Pota, Poti, Nati, Natin,* and in-laws.
* **Smart AI-Assisted Branch Suggestions:** Automatically detects missing immediate and extended relations around the selected person (`+ Papa`, `+ Maa`, `+ Beta`, `+ Beti`, `+ Bua`, `+ Uncle (Chacha)`, `+ Uncle (Mama)`, `+ Dada`, `+ Dadi`) and links them into the proper generation with one tap.
* **Multi-Tenancy Family Collaboration:**
  * **Surname Discovery:** Search existing family trees by surname and submit a join request for admin approval.
  * **Instant Invite Codes:** Share an 8-character invite code for immediate family access.
  * **Row-Level Security (RLS):** Every family workspace is strictly isolated in PostgreSQL so only approved tree members can view or edit records.
* **Portraits & Vector PDF Export:** Upload circular member portraits to Supabase Storage and generate clean, printable multi-generation family tree PDFs.
* **In-App Account & Data Deletion:** Users can sign out or permanently delete their account and associated family trees directly from **Account & Privacy → Delete Account & All Data**.

---

## Tech Stack

| Layer | Technology |
| :--- | :--- |
| **Frontend** | Flutter (Dart) — Web, Android, iOS |
| **Backend & Auth** | Supabase (PostgreSQL, Row-Level Security, RPC Functions, Auth, Storage) |
| **PDF & Printing** | `pdf` & `printing` packages |
| **CI/CD & Hosting** | GitHub Actions (`android.yml` & `web.yml`) + GitHub Pages |

---

## Project Structure

```text
kulvriksh/
├── .github/workflows/
│   ├── android.yml                  # Automated Android APK build & icon generation
│   └── web.yml                      # Automated Flutter Web build & GitHub Pages deploy
├── assets/
│   └── logo.png                     # Banyan tree app icon & branding asset
├── lib/
│   ├── main.dart                    # App entry point, Supabase initialization & auth gate
│   ├── models/
│   │   └── tree_models.dart           # FamilyTree, Person, and TreeRelationship models
│   ├── screens/
│   │   ├── auth_screen.dart           # Sign In / Sign Up screen
│   │   └── home_tree_screen.dart      # Interactive tree canvas, Rishta bar & tree management
│   ├── services/
│   │   ├── indian_relation_service.dart # Graph traversal for Indian Rishte & smart suggestions
│   │   ├── photo_service.dart         # Portrait image picker & Supabase Storage uploader
│   │   └── print_service.dart         # Vector PDF family tree generator & print preview
│   └── widgets/
