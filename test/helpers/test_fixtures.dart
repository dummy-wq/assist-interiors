import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:assist_interiors_dashboard/core/constants/app_constants.dart';
import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/core/theme/app_colors.dart';

class TestFixtures {
  TestFixtures._();

  static Future<void> seedFillerMaterialRequestsIfEmpty() async {
    // Intentionally empty: materials start clean with zero pre-filled boxes.
  }

  static Future<void> seedFillerAmendmentsIfEmpty() async {
    final existing = StorageService.getAmendments();
    if (existing.isNotEmpty) return;

    final defaultAmendments = <Map<String, dynamic>>[
      {
        'id': 'AMD-2026-101',
        'title': 'Private Cinema Dolby Atmos Acoustic Baffle & Suede Wall',
        'project': 'Veridian Golf Links Residence',
        'initiatedBy': 'Client Request',
        'costImpact': '+₹ 4,20,000',
        'timelineImpact': '+6 Days',
        'priority': 'High',
        'status': 'Client Approved',
        'requestedBy': 'Justice Siddharth Luthra',
        'description': 'Upgraded basement lounge to a 9.2.4 Dolby Atmos screening room with concealed acoustic timber slat absorbers and alcantara wall panels.',
        'clientSignOffDate': '12 Nov 2026',
        'color': AppColors.success,
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 3))
            .toIso8601String(),
      },
      {
        'id': 'AMD-2026-102',
        'title': 'Cantilevered Brass & Onyx Floating Bar Counter',
        'project': 'Saffron Heritage Courtyard Villa',
        'initiatedBy': 'Design Refinement',
        'costImpact': '+₹ 2,95,000',
        'timelineImpact': '+4 Days',
        'priority': 'Medium',
        'status': 'Under Review',
        'requestedBy': 'Vikram Malhotra (Designer)',
        'description': 'Backlit honey onyx monolithic bar island with concealed structural steel cantilever bracket and PVD brushed champagne brass fascia.',
        'clientSignOffDate': 'Pending Client Sign-off',
        'color': AppColors.warning,
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 2))
            .toIso8601String(),
      },
      {
        'id': 'AMD-2026-103',
        'title': 'Double-Glazed Thermal Break Balcony Slider Frame Upgrade',
        'project': 'Solstice Terrace Duplex 19B',
        'initiatedBy': 'Site Engineering Condition',
        'costImpact': '+₹ 1,65,000',
        'timelineImpact': '+8 Days',
        'priority': 'Urgent',
        'status': 'In Execution',
        'requestedBy': 'Suresh Kumar (Supervisor)',
        'description': 'High wind-load exposure on 19th-floor terrace required upgrading standard slim-profile aluminum track to reinforced acoustic DGU system.',
        'clientSignOffDate': '09 Nov 2026',
        'color': AppColors.info,
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 4))
            .toIso8601String(),
      },
      {
        'id': 'AMD-2026-104',
        'title': 'Heated Italian Travertine Spa Deck & Steam Enclosure',
        'project': 'Aurelia Sea-Facing Penthouse 42',
        'initiatedBy': 'Client Request',
        'costImpact': '+₹ 3,50,000',
        'timelineImpact': '+5 Days',
        'priority': 'Medium',
        'status': 'Completed',
        'requestedBy': 'Mrs. Rhea Birla',
        'description': 'Added underfloor electric radiant heating mat and frameless low-iron glass steam generator enclosure in the master bath suite.',
        'clientSignOffDate': '02 Nov 2026',
        'color': AppColors.brandPeach,
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 8))
            .toIso8601String(),
      },
    ];

    await StorageService.saveAmendments(defaultAmendments);
  }

  /// Clears outdated placeholder data when upgrading seed version and populates
  /// fresh showcase data across all modules (Projects, Sales Leads, Tasks,
  /// Vendors, Invoices, Expenses, Material Requests, Amendments, Site Logs, Milestones).
  static Future<void> seedFillerProjectsIfEmpty() async {
    final existing = StorageService.getProjects();
    if (existing.isNotEmpty) return;

    final fillerProjects = <Map<String, dynamic>>[
      {
        'id': 'proj_showcase_101',
        'name': 'Aurelia Sea-Facing Penthouse 42',
        'location': 'Worli Sea Face, Mumbai',
        'client': 'Vikramaditya & Rhea Birla',
        'category': 'Residential',
        'status': 'Completed',
        'isDelayed': false,
        'type': '6,800 sq ft Sky Penthouse',
        'budget': '₹ 3,40,00,000',
        'spent': '₹ 3,32,00,000',
        'pm': 'Ananya Sen',
        'supervisor': 'Suresh Kumar',
        'handover': '12 Nov 2026',
        'color': const Color(0xFFD96B43), // Terracotta Brick
        'swatchName': 'Terracotta Brick',
        'isChecklistOpen': false,
        'stages': <Map<String, dynamic>>[
          {'title': 'Laser 3D LiDAR Survey & Structural Audit', 'isDone': true},
          {'title': 'Bespoke Spatial Moodboard & BOQ Sign-off', 'isDone': true},
          {'title': 'Civil Acoustic Masonry & Waterproofing', 'isDone': true},
          {'title': 'VRV HVAC Ducting & Lutron QSX Rough-ins', 'isDone': true},
          {
            'title': 'Bookmatched Statuario & Chevron Oak Flooring',
            'isDone': true,
          },
          {
            'title': 'Smoked Eucalyptus Veneer & Wardrobe Millwork',
            'isDone': true,
          },
          {
            'title': 'Architectural Cove Lighting & Soft Furnishings',
            'isDone': true,
          },
          {'title': 'White-Glove Snagging & Key Handover', 'isDone': true},
        ],
        'photos': <Map<String, dynamic>>[
          {
            'id': 'photo_aur_01',
            'title': 'Double-Height Sea-Facing Lounge Bookmatched Marble',
            'tag': 'Living Room',
            'timestamp': '08 Nov 2026, 05:15 PM',
            'capturedBy': 'Suresh Kumar',
          },
          {
            'id': 'photo_aur_02',
            'title': 'Master Suite Smoked Oak Walk-In Wardrobe Joinery',
            'tag': 'Master Bed',
            'timestamp': '10 Nov 2026, 02:30 PM',
            'capturedBy': 'Suresh Kumar',
          },
          {
            'id': 'photo_aur_03',
            'title': 'Lutron Architectural Scene Commissioning',
            'tag': 'Electrical',
            'timestamp': '11 Nov 2026, 06:45 PM',
            'capturedBy': 'Ananya Sen',
          },
        ],
      },
      {
        'id': 'proj_showcase_102',
        'name': 'Veridian Golf Links Residence',
        'location': 'Golf Links, Lutyens New Delhi',
        'client': 'Justice Siddharth & Nandini Luthra',
        'category': 'Residential',
        'status': 'On Track',
        'isDelayed': false,
        'type': '8,200 sq ft Heritage Bungalow',
        'budget': '₹ 2,80,00,000',
        'spent': '₹ 1,68,00,000',
        'pm': 'Ananya Sen',
        'supervisor': 'Suresh Kumar',
        'handover': '18 Dec 2026',
        'color': const Color(0xFF4E7D63), // Forest Sage
        'swatchName': 'Forest Sage',
        'isChecklistOpen': false,
        'stages': <Map<String, dynamic>>[
          {'title': 'Architectural GFC Drawings & BOQ Lock', 'isDone': true},
          {
            'title': 'Structural Retrofitting & Courtyard Skylight',
            'isDone': true,
          },
          {
            'title': 'Underfloor Hydronic Piping & MEP Conduits',
            'isDone': true,
          },
          {'title': 'Calacatta Oro Marble Dry-Lay & Polishing', 'isDone': true},
          {
            'title': 'Chef Island Kitchen & Burma Teak Paneling',
            'isDone': false,
          },
          {
            'title': 'Bespoke Brass Chandeliers & Final Styling',
            'isDone': false,
          },
        ],
        'photos': <Map<String, dynamic>>[
          {
            'id': 'photo_ver_01',
            'title': 'Central Atrium Skylight Steel Trusses & Glazing',
            'tag': 'Civil',
            'timestamp': '14 Nov 2026, 11:20 AM',
            'capturedBy': 'Suresh Kumar',
          },
          {
            'id': 'photo_ver_02',
            'title': 'Calacatta Oro Slab Inspection & Dry-Lay Alignment',
            'tag': 'Flooring',
            'timestamp': '16 Nov 2026, 03:40 PM',
            'capturedBy': 'Suresh Kumar',
          },
        ],
      },
      {
        'id': 'proj_showcase_103',
        'name': 'Solstice Terrace Duplex 19B',
        'location': '100ft Road, Indiranagar, Bengaluru',
        'client': 'Devika & Pranav Narayan',
        'category': 'Residential',
        'status': 'Delayed',
        'isDelayed': true,
        'type': '4,400 sq ft Biophilic Duplex',
        'budget': '₹ 1,55,00,000',
        'spent': '₹ 82,00,000',
        'pm': 'Ananya Sen',
        'supervisor': 'Suresh Kumar',
        'handover': '05 Jan 2027',
        'color': const Color(0xFF4A6B82), // Slate Steel
        'swatchName': 'Slate Steel',
        'isChecklistOpen': false,
        'stages': <Map<String, dynamic>>[
          {'title': 'Spatial Zoning & 3D Walkthrough Sign-off', 'isDone': true},
          {
            'title': 'Acoustic Ceiling Framing & Electrical Routing',
            'isDone': true,
          },
          {
            'title': 'Double-Glazed Terrace Slider & Deck Pergola',
            'isDone': false,
          },
          {
            'title': 'Custom Fluted Glass Study & Bar Millwork',
            'isDone': false,
          },
          {
            'title': 'Snag Rectification & Acoustic Glazing Handover',
            'isDone': false,
          },
        ],
        'photos': <Map<String, dynamic>>[
          {
            'id': 'photo_sol_01',
            'title': 'Terrace Structural Beam Drop & Slider Track Recce',
            'tag': 'Site Snag',
            'timestamp': '13 Nov 2026, 01:15 PM',
            'capturedBy': 'Suresh Kumar',
          },
        ],
      },
      {
        'id': 'proj_showcase_104',
        'name': 'Saffron Heritage Courtyard Villa',
        'location': 'Road No. 36, Jubilee Hills, Hyderabad',
        'client': 'Dr. Aravind & Shalini Reddy',
        'category': 'Residential',
        'status': 'Design and Planning',
        'isDelayed': false,
        'type': '6,100 sq ft Courtyard Villa',
        'budget': '₹ 2,15,00,000',
        'spent': '₹ 24,00,000',
        'pm': 'Ananya Sen',
        'supervisor': 'Suresh Kumar',
        'handover': '22 Feb 2027',
        'color': const Color(0xFFB38B59), // Warm Ochre
        'swatchName': 'Warm Ochre',
        'isChecklistOpen': false,
        'stages': <Map<String, dynamic>>[
          {
            'title': 'Site Topographical Survey & Concept Brief',
            'isDone': true,
          },
          {
            'title': '3D Courtyard Renders & Material Palette Sign-off',
            'isDone': false,
          },
          {'title': 'Civil Demolition & Lime Plaster Prep', 'isDone': false},
          {'title': 'MEP & Smart Home Automation Conduiting', 'isDone': false},
          {
            'title': 'Handcrafted Athangudi Tile & Teak Joinery',
            'isDone': false,
          },
          {
            'title': 'Landscape Lighting & Final Commissioning',
            'isDone': false,
          },
        ],
        'photos': <Map<String, dynamic>>[
          {
            'id': 'photo_saf_01',
            'title': 'Existing Courtyard Colonade & Daylight Study',
            'tag': 'Survey',
            'timestamp': '15 Nov 2026, 10:00 AM',
            'capturedBy': 'Vikram Malhotra',
          },
        ],
      },
    ];

    await StorageService.saveProjects(fillerProjects);

    if (StorageService.getInvoices().isEmpty) {
      await StorageService.saveInvoices([
        {
          'id': 'inv_showcase_01',
          'invoiceNumber': 'INV-2026-201',
          'title': 'Aurelia Penthouse 42 — Final Handover Tranche',
          'client': 'Vikramaditya & Rhea Birla',
          'project': 'Aurelia Sea-Facing Penthouse 42',
          'projectId': 'proj_showcase_101',
          'leadId': 'lead_showcase_005',
          'leadName': 'Vikramaditya & Rhea Birla',
          'amount': '₹ 68,00,000',
          'status': 'Settled',
          'date': '10 Nov 2026',
          'dueDate': '12 Nov 2026',
          'statusColor': AppColors.success,
          'qrCodeBase64': AppConstants.samplePaymentQrBase64,
          'upiId': AppConstants.defaultUpiId,
        },
        {
          'id': 'inv_showcase_02',
          'invoiceNumber': 'INV-2026-204',
          'title': 'Veridian Golf Links — Milestone 3 (Marble & Millwork)',
          'client': 'Justice Siddharth & Nandini Luthra',
          'project': 'Veridian Golf Links Residence',
          'projectId': 'proj_showcase_102',
          'leadId': 'lead_showcase_002',
          'leadName': 'Justice Siddharth & Nandini Luthra',
          'amount': '₹ 56,00,000',
          'status': 'Pending Payment',
          'date': '14 Nov 2026',
          'dueDate': '24 Nov 2026',
          'statusColor': AppColors.warning,
          'qrCodeBase64': AppConstants.samplePaymentQrBase64,
          'upiId': AppConstants.defaultUpiId,
        },
        {
          'id': 'inv_showcase_03',
          'invoiceNumber': 'INV-2026-207',
          'title': 'Solstice Duplex 19B — MEP & Structural Glazing Tranche',
          'client': 'Devika & Pranav Narayan',
          'project': 'Solstice Terrace Duplex 19B',
          'projectId': 'proj_showcase_103',
          'leadId': 'lead_showcase_003',
          'leadName': 'Devika & Pranav Narayan',
          'amount': '₹ 31,00,000',
          'status': 'Settled',
          'date': '05 Nov 2026',
          'dueDate': '12 Nov 2026',
          'statusColor': AppColors.success,
          'qrCodeBase64': AppConstants.samplePaymentQrBase64,
          'upiId': AppConstants.defaultUpiId,
        },
        {
          'id': 'inv_showcase_04',
          'invoiceNumber': 'INV-2026-210',
          'title':
              'Saffron Courtyard Villa — 10% Mobilization & Design Retainer',
          'client': 'Dr. Aravind & Shalini Reddy',
          'project': 'Saffron Heritage Courtyard Villa',
          'projectId': 'proj_showcase_104',
          'leadId': 'lead_showcase_004',
          'leadName': 'Dr. Aravind & Shalini Reddy',
          'amount': '₹ 21,50,000',
          'status': 'Pending Payment',
          'date': '16 Nov 2026',
          'dueDate': '23 Nov 2026',
          'statusColor': AppColors.warning,
          'qrCodeBase64': AppConstants.samplePaymentQrBase64,
          'upiId': AppConstants.defaultUpiId,
        },
      ]);
    }

    if (StorageService.getExpenses().isEmpty) {
      await StorageService.saveExpenses([
        {
          'id': 'exp_showcase_01',
          'title': 'Calacatta Oro Slab Lot #14 & Air-Suspension Freight',
          'category': 'Material Procurement',
          'amount': '₹ 18,40,000',
          'project': 'Veridian Golf Links Residence',
          'status': 'Disbursed',
          'date': '12 Nov 2026',
          'color': AppColors.brandPeach,
        },
        {
          'id': 'exp_showcase_02',
          'title': 'Lutron QSX Processors & DALI Driver Batch',
          'category': 'Electrical & Automation',
          'amount': '₹ 12,60,000',
          'project': 'Aurelia Sea-Facing Penthouse 42',
          'status': 'Disbursed',
          'date': '08 Nov 2026',
          'color': AppColors.info,
        },
        {
          'id': 'exp_showcase_03',
          'title': 'Custom Acoustic DGU Slider Extrusions & Site Rigging',
          'category': 'Site Civil & Glazing',
          'amount': '₹ 6,75,000',
          'project': 'Solstice Terrace Duplex 19B',
          'status': 'Disbursed',
          'date': '14 Nov 2026',
          'color': AppColors.warning,
        },
      ]);
    }

    await seedFillerTasksIfEmpty();
    await seedFillerVendorsIfEmpty();
    await seedFillerMaterialRequestsIfEmpty();
    await seedFillerAmendmentsIfEmpty();
    await seedFillerLeadsIfEmpty();
    await seedFillerSiteLogsIfEmpty();
    await seedFillerMilestonesIfEmpty();
  }

  static Future<void> seedFillerTasksIfEmpty() async {
    if (StorageService.getTasks().isNotEmpty) return;

    await StorageService.saveTasks([
      {
        'id': 'TSK-2026-301',
        'title': 'Approve acoustic DGU shop drawings for 19th-floor terrace',
        'description': 'Verify wind-load calculations and thermal-break mullion profiles with structural consultant.',
        'project': 'Solstice Terrace Duplex 19B',
        'assignee': 'Vikram Malhotra (Designer)',
        'department': 'Design & Architecture',
        'priority': 'Urgent',
        'status': 'In Progress',
        'deadline': 'Today, 06:00 PM',
        'dueDate': DateFormat('dd MMM yyyy').format(DateTime.now()),
        'color': AppColors.error,
        'statusColor': AppColors.error,
      },
      {
        'id': 'TSK-2026-302',
        'title': 'Supervise Calacatta Oro bookmatch dry-lay in central atrium',
        'description':
            'Confirm vein continuity across 18 slabs before epoxy bedding.',
        'project': 'Veridian Golf Links Residence',
        'assignee': 'Suresh Kumar (Supervisor)',
        'department': 'Site Execution & Civil',
        'priority': 'High',
        'status': 'In Progress',
        'deadline': 'Tomorrow',
        'dueDate': DateFormat('dd MMM yyyy')
            .format(DateTime.now().add(const Duration(days: 1))),
        'color': AppColors.warning,
        'statusColor': AppColors.warning,
      },
      {
        'id': 'TSK-2026-303',
        'title': 'Present courtyard lighting & Burma teak ceiling renders',
        'description': 'Walk Dr. & Mrs. Reddy through warm 2700K indirect lighting scenes.',
        'project': 'Saffron Heritage Courtyard Villa',
        'assignee': 'Vikram Malhotra (Designer)',
        'department': 'Design & Architecture',
        'priority': 'Medium',
        'status': 'Review Required',
        'deadline': 'In 2 Days',
        'dueDate': DateFormat('dd MMM yyyy')
            .format(DateTime.now().add(const Duration(days: 2))),
        'color': AppColors.info,
        'statusColor': AppColors.info,
      },
      {
        'id': 'TSK-2026-304',
        'title': 'Release 50% advance PO for Blum Legrabox kitchen hardware',
        'description': 'Cross-check proforma invoice against approved modular kitchen BOQ.',
        'project': 'Veridian Golf Links Residence',
        'assignee': 'Pooja Iyer (Accounts)',
        'department': 'Accounts & Billing',
        'priority': 'Medium',
        'status': 'In Progress',
        'deadline': 'In 3 Days',
        'dueDate': DateFormat('dd MMM yyyy')
            .format(DateTime.now().add(const Duration(days: 3))),
        'color': AppColors.brandPeach,
        'statusColor': AppColors.brandPeach,
      },
      {
        'id': 'TSK-2026-305',
        'title': 'Sign off final snagging dossier & warranty certificates',
        'description': 'Hand over MEP as-built drawings, Lutron scene backup, and appliance warranties.',
        'project': 'Aurelia Sea-Facing Penthouse 42',
        'assignee': 'Ananya Sen (PM)',
        'department': 'Project Management',
        'priority': 'High',
        'status': 'Completed',
        'deadline': 'Completed',
        'dueDate': '12 Nov 2026',
        'color': AppColors.success,
        'statusColor': AppColors.success,
      },
    ]);
  }

  static Future<void> seedFillerVendorsIfEmpty() async {
    if (StorageService.getVendors().isNotEmpty) return;

    await StorageService.saveVendors([
      {
        'id': 'VND-2026-01',
        'name': 'Carrara Stone & Surfaces',
        'category': 'Italian Marble & Tiles',
        'contact': 'Arjun Singhvi',
        'contactPerson': 'Arjun Singhvi',
        'phone': '+91 98201 44510',
        'email': 'arjun@carrarastone.in',
        'city': 'Mumbai / Kishangarh',
        'rating': '4.9',
        'openPOs': 2,
        'paymentStatus': 'Partial',
        'status': 'Active',
        'amountDue': '₹ 4,48,000',
        'outstanding': '₹ 4,48,000',
        'notes': 'Direct importer of bookmatched Statuario & Calacatta Oro.',
        'color': AppColors.warning,
      },
      {
        'id': 'VND-2026-02',
        'name': 'Hafele & Blum Architectural Hub',
        'category': 'Hardware & Fittings',
        'contact': 'Nikhil Malhotra',
        'contactPerson': 'Nikhil Malhotra',
        'phone': '+91 98114 77820',
        'email': 'orders@hafeleblumhub.in',
        'city': 'New Delhi',
        'rating': '4.8',
        'openPOs': 3,
        'paymentStatus': 'Pending',
        'status': 'Active',
        'amountDue': '₹ 2,64,000',
        'outstanding': '₹ 2,64,000',
        'notes':
            'Authorized studio partner for Servo-Drive and tandem systems.',
        'color': AppColors.error,
      },
      {
        'id': 'VND-2026-03',
        'name': 'Decowood & Century Veneers',
        'category': 'Plywood & Veneer',
        'contact': 'Mahesh Bhargava',
        'contactPerson': 'Mahesh Bhargava',
        'phone': '+91 98452 33901',
        'email': 'mahesh@decowoodstudio.in',
        'city': 'Gurugram',
        'rating': '4.7',
        'openPOs': 1,
        'paymentStatus': 'Partial',
        'status': 'Active',
        'amountDue': '₹ 1,90,000',
        'outstanding': '₹ 1,90,000',
        'notes':
            'Sequential crown-cut Burma teak and smoked eucalyptus flitches.',
        'color': AppColors.warning,
      },
      {
        'id': 'VND-2026-04',
        'name': 'Lumina Smart Controls',
        'category': 'Electrical & Automation',
        'contact': 'Rohan Kulkarni',
        'contactPerson': 'Rohan Kulkarni',
        'phone': '+91 99208 61234',
        'email': 'rohan@luminacontrols.in',
        'city': 'Mumbai',
        'rating': '4.9',
        'openPOs': 0,
        'paymentStatus': 'Complete',
        'status': 'Active',
        'amountDue': '₹ 0',
        'outstanding': '₹ 0',
        'notes': 'Lutron HomeWorks QSX & KNX certified integration partner.',
        'color': AppColors.success,
      },
      {
        'id': 'VND-2026-05',
        'name': 'Saint-Gobain Studio Glassworks',
        'category': 'Lighting & Fixtures',
        'contact': 'Divya Krishnan',
        'contactPerson': 'Divya Krishnan',
        'phone': '+91 98804 51920',
        'email': 'divya@sgstudioglass.in',
        'city': 'Bengaluru',
        'rating': '4.8',
        'openPOs': 1,
        'paymentStatus': 'Partial',
        'status': 'Active',
        'amountDue': '₹ 1,53,000',
        'outstanding': '₹ 1,53,000',
        'notes':
            'Acoustic DGU glazing, low-iron mirrors, and PVD brass partitions.',
        'color': AppColors.warning,
      },
    ]);
  }

  static Future<void> seedFillerSiteLogsIfEmpty() async {
    if (StorageService.getSiteLogs().isNotEmpty) return;

    await StorageService.saveSiteLogs([
      {
        'id': 'LOG-2026-01',
        'project': 'Veridian Golf Links Residence',
        'supervisor': 'Suresh Kumar',
        'workersCount': 22,
        'note': 'Atrium Calacatta marble dry-lay 80% complete. MEP pressure test passed at 6 bar.',
        'timestamp': 'Today, 04:15 PM',
      },
      {
        'id': 'LOG-2026-02',
        'project': 'Solstice Terrace Duplex 19B',
        'supervisor': 'Suresh Kumar',
        'workersCount': 14,
        'note': 'Terrace slider sub-frame laser-leveled. Acoustic ceiling mineral wool batting installed.',
        'timestamp': 'Yesterday, 06:00 PM',
      },
    ]);
  }

  static Future<void> seedFillerMilestonesIfEmpty() async {
    if (StorageService.getMilestones().isNotEmpty) return;

    await StorageService.saveMilestones([
      {
        'id': 'MS-2026-01',
        'title': 'Calacatta Atrium Flooring & Brass Inlay Sign-off',
        'project': 'Veridian Golf Links Residence',
        'owner': 'Ananya Sen',
        'deadline': 'In 4 Days',
        'status': 'On Track',
        'color': AppColors.success,
        'statusColor': AppColors.success,
      },
      {
        'id': 'MS-2026-02',
        'title': 'Acoustic Terrace DGU Frame Delivery & Rigging',
        'project': 'Solstice Terrace Duplex 19B',
        'owner': 'Suresh Kumar',
        'deadline': 'Urgent • 2 Days',
        'status': 'Delayed',
        'color': AppColors.error,
        'statusColor': AppColors.error,
      },
    ]);
  }

  static Future<void> seedFillerLeadsIfEmpty() async {
    final existing = StorageService.getLeads();
    if (existing.isNotEmpty) return;

    final today = DateFormat('dd MMM yyyy').format(DateTime.now());
    final tomorrow = DateFormat('dd MMM yyyy')
        .format(DateTime.now().add(const Duration(days: 1)));
    final inThreeDays = DateFormat('dd MMM yyyy')
        .format(DateTime.now().add(const Duration(days: 3)));

    final defaultLeads = <Map<String, dynamic>>[
      {
        'id': 'lead_showcase_001',
        'client': 'Ishaan & Tara Malhotra',
        'name': 'Ishaan & Tara Malhotra',
        'phone': '+91 98111 45020',
        'scope': '6BHK Heritage Bungalow Turnkey',
        'location': 'Amrita Shergill Marg, New Delhi',
        'estValue': '₹ 4,20,00,000',
        'referralSource': 'Architect Partner',
        'referralBy': 'Ar. Kabir Singh',
        'stage': 'Lead',
        'status': 'Lead',
        'nextCallDate': today,
        'nextCallTime': '11:30 AM',
        'reminderNote': 'Discovery call to discuss Lutyens heritage conservation norms and scope.',
        'isConverted': false,
        'convertedToProject': null,
        'createdAt': DateTime.now()
            .subtract(const Duration(hours: 6))
            .toIso8601String(),
        'notes': [
          {
            'date': DateFormat('dd MMM yyyy, hh:mm a')
                .format(DateTime.now().subtract(const Duration(hours: 6))),
            'text': 'Referred by Ar. Kabir Singh. Family seeking warm modernist interiors with private art gallery lighting.',
          },
        ],
      },
      {
        'id': 'lead_showcase_002',
        'client': 'Raghavendra & Kriti Rao',
        'name': 'Raghavendra & Kriti Rao',
        'phone': '+91 98450 77812',
        'scope': '4BHK Sky Villa Interiors',
        'location': 'Sadashivanagar, Bengaluru',
        'estValue': '₹ 1,85,00,000',
        'referralSource': 'Client Referral',
        'referralBy': 'Vikramaditya Birla',
        'stage': 'Followup (Call)',
        'status': 'Followup (Call)',
        'nextCallDate': today,
        'nextCallTime': '03:00 PM',
        'reminderNote': 'Follow up on initial spatial zoning options and confirm weekend site recce.',
        'isConverted': false,
        'convertedToProject': null,
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 2))
            .toIso8601String(),
        'notes': [
          {
            'date': DateFormat('dd MMM yyyy, hh:mm a')
                .format(DateTime.now().subtract(const Duration(days: 2))),
            'text': 'Introductory call completed. Shared portfolio of Aurelia Penthouse 42.',
          },
        ],
      },
      {
        'id': 'lead_showcase_003',
        'client': 'Zoya & Farhan Merchant',
        'name': 'Zoya & Farhan Merchant',
        'phone': '+91 98203 91400',
        'scope': 'Sea-View Triplex Fitout',
        'location': 'Pali Hill, Bandra West, Mumbai',
        'estValue': '₹ 2,95,00,000',
        'referralSource': 'Instagram / Social Media',
        'referralBy': '@assistinteriors.studio',
        'stage': 'Site Visit',
        'status': 'Site Visit',
        'nextCallDate': tomorrow,
        'nextCallTime': '04:30 PM',
        'reminderNote':
            'On-site LiDAR measurement and structural beam inspection with PM.',
        'isConverted': false,
        'convertedToProject': null,
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 4))
            .toIso8601String(),
        'notes': [
          {
            'date': DateFormat('dd MMM yyyy, hh:mm a')
                .format(DateTime.now().subtract(const Duration(days: 4))),
            'text': 'Shell possession received by client. Laser recce scheduled with design lead.',
          },
        ],
      },
      {
        'id': 'lead_showcase_004',
        'client': 'Harshvardhan & Mira Jindal',
        'name': 'Harshvardhan & Mira Jindal',
        'phone': '+91 98102 66319',
        'scope': '5BHK Turnkey Residence & Spa Deck',
        'location': 'Vasant Vihar, New Delhi',
        'estValue': '₹ 3,60,00,000',
        'referralSource': 'Real Estate Consultant',
        'referralBy': 'Sotheby’s Realty India',
        'stage': 'BOQ',
        'status': 'BOQ',
        'nextCallDate': inThreeDays,
        'nextCallTime': '12:00 PM',
        'reminderNote': 'Present itemized FF&E BOQ, Italian marble slab schedule, and 4K renders.',
        'isConverted': false,
        'convertedToProject': null,
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 6))
            .toIso8601String(),
        'notes': [
          {
            'date': DateFormat('dd MMM yyyy, hh:mm a')
                .format(DateTime.now().subtract(const Duration(days: 6))),
            'text': 'Site visit completed. Client shortlisted Calacatta Oro and fluted walnut joinery.',
          },
        ],
      },
      {
        'id': 'lead_showcase_005',
        'client': 'Vikramaditya & Rhea Birla',
        'name': 'Vikramaditya & Rhea Birla',
        'phone': '+91 98200 11888',
        'scope': '6,800 sq ft Sky Penthouse Turnkey',
        'location': 'Worli Sea Face, Mumbai',
        'estValue': '₹ 3,40,00,000',
        'referralSource': 'Client Referral',
        'referralBy': 'Executive Studio Board',
        'stage': 'Approved',
        'status': 'Approved',
        'nextCallDate': tomorrow,
        'nextCallTime': '05:00 PM',
        'reminderNote':
            'Post-handover white-glove walkthrough and art curation sign-off.',
        'isConverted': true,
        'convertedToProject': 'Aurelia Sea-Facing Penthouse 42',
        'createdAt': DateTime.now()
            .subtract(const Duration(days: 15))
            .toIso8601String(),
        'notes': [
          {
            'date': DateFormat('dd MMM yyyy, hh:mm a')
                .format(DateTime.now().subtract(const Duration(days: 15))),
            'text': 'BOQ signed off and converted to turnkey execution project Aurelia Sea-Facing Penthouse 42.',
          },
        ],
      },
    ];

    await StorageService.saveLeads(defaultLeads);
  }
}
