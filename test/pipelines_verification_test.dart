import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/core/utils/currency_utils.dart';
import 'package:assist_interiors_dashboard/features/sales/services/sales_pipeline_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'assist_clean_delivery_wiped_v3': true,
    });
    await StorageService.init(await SharedPreferences.getInstance());
  });

  test(
    'End-to-end verification of all 5 pipelines: Sales->Project handoff, '
    'Milestones/Muster Roll, Material Requests, Financial Math, and '
    'Archive/Trash cascade + restore + empty remote snapshot sync',
    () async {
      // 1. Sales -> Project Initiation Handoff (no fake budget, no default milestones/drawings/material requests/invoices)
      final lead = <String, dynamic>{
        'id': 'LEAD-101',
        'client': 'Rohan Mehta',
        'location': 'Indiranagar 3BHK',
        'scope': 'Turnkey Interior',
        'stage': 'Lead',
      };
      await StorageService.saveLeads([lead]);

      await SalesPipelineService.updateLeadStage(
        lead: lead,
        newStage: 'Followup (Call)',
      );
      await SalesPipelineService.updateLeadStage(
        lead: lead,
        newStage: 'Site Visit',
      );
      await SalesPipelineService.updateLeadStage(lead: lead, newStage: 'BOQ');

      final res = await SalesPipelineService.approveLeadAndMoveToProjects(lead);
      final proj = Map<String, dynamic>.from(res['project'] as Map);
      final projId = proj['id'].toString();
      final projName = proj['name'].toString();

      expect(StorageService.getProjects().length, 1);
      expect(proj['budget'], '₹ 0'); // No invented ₹25L budget
      expect((proj['stages'] as List).isEmpty, isTrue); // No default milestones
      expect(StorageService.getDesignItems().isEmpty, isTrue); // No default drawing
      expect(StorageService.getInvoices().isEmpty, isTrue); // No mobilisation advance
      expect(StorageService.getMaterialRequests().isEmpty, isTrue); // No dummy indent

      // Re-approving same lead does not duplicate project
      await SalesPipelineService.approveLeadAndMoveToProjects(lead);
      expect(StorageService.getProjects().length, 1);

      // 2. Project Execution, Milestones, Budget & Muster Roll
      proj['budget'] = '₹ 18,50,000';
      proj['color'] = const Color(0xFFF3B9A8); // Nested Color serialization check!
      proj['stages'] = [
        {'title': 'Civil & Electrical', 'isDone': true},
        {'title': 'Modular Carpentry', 'isDone': false},
      ];
      await StorageService.saveProjects([proj]);
      final savedProj = StorageService.getProjects().single;
      expect(savedProj['progress'], closeTo(0.5, 0.001));

      await StorageService.saveDesignItems([
        {'id': 'DRW-1', 'title': 'Floor Plan', 'project': projName, 'projectId': projId},
      ]);
      await StorageService.saveTasks([
        {'id': 'TSK-1', 'title': 'False Ceiling', 'project': projName, 'projectId': projId},
      ]);
      await StorageService.saveLabourRoll([
        {'id': 'LAB-1', 'workerName': 'Ramesh', 'project': projName, 'projectId': projId},
      ]);

      // 3 & 4. Material Request + Financial Math (Contract, Receipts, Expenses with Vendor)
      await StorageService.saveMaterialRequests([
        {
          'id': 'MR-1',
          'itemName': '18mm BWP Plywood',
          'project': projName,
          'projectId': projId,
          'status': 'Paid',
          'isPaid': true,
          'estimatedCost': '₹ 85,000',
        },
      ]);
      await StorageService.saveInvoices([
        {'id': 'INV-1', 'title': 'Stage 1 Billing', 'project': projName, 'projectId': projId, 'amount': '₹ 5,00,000'},
      ]);
      await StorageService.saveReceipts([
        {'id': 'REC-1', 'title': 'Stage 1 Receipt', 'project': projName, 'projectId': projId, 'amount': '₹ 5,00,000'},
      ]);
      await StorageService.saveExpenses([
        {
          'id': 'EXP-1',
          'title': 'Plywood Purchase',
          'vendor': 'CenturyPly Authorized',
          'project': projName,
          'projectId': projId,
          'amount': '₹ 1,20,000',
        },
        {
          // Linked expense from MR-1 -> must NOT be double counted!
          'id': 'EXP-MR-1',
          'materialRequestId': 'MR-1',
          'title': 'Materials: 18mm BWP Plywood',
          'vendor': 'CenturyPly Authorized',
          'project': projName,
          'projectId': projId,
          'amount': '₹ 85,000',
        },
      ]);

      expect(StorageService.computeProjectSpent(savedProj), 205000);
      expect(StorageService.formatProjectSpent(savedProj), '₹ 2,05,000');
      final act = StorageService.getProjectActivityCounts(savedProj);
      expect(act.openTasks, 1);
      expect(act.totalTasks, 1);
      expect(act.drawings, 1);
      expect(act.photos, 0);

      expect(CurrencyUtils.parseBudget(savedProj['budget']), 1850000);
      expect(
        CurrencyUtils.parseBudget(StorageService.getReceipts().single['amount']) -
            CurrencyUtils.parseBudget(StorageService.getExpenses().first['amount']),
        380000,
      );
      expect(StorageService.getExpenses().first['vendor'], 'CenturyPly Authorized');

      // 5a. Archive Cascade (including Color object & Muster Roll) + Restore
      await StorageService.archiveProjectCascade(savedProj);
      expect(StorageService.getProjects().isEmpty, isTrue);
      expect(StorageService.getDesignItems().isEmpty, isTrue);
      expect(StorageService.getMaterialRequests().isEmpty, isTrue);
      expect(StorageService.getTasks().isEmpty, isTrue);
      expect(StorageService.getInvoices().isEmpty, isTrue);
      expect(StorageService.getReceipts().isEmpty, isTrue);
      expect(StorageService.getExpenses().isEmpty, isTrue);
      expect(StorageService.getLabourRoll().isEmpty, isTrue);

      final archivedProjEntry = StorageService.getArchivedItems()
          .firstWhere((e) => e['type'] == 'project');
      await StorageService.restoreArchivedItem(
        archivedProjEntry['archiveId'].toString(),
      );

      expect(StorageService.getProjects().length, 1);
      expect(StorageService.getDesignItems().length, 1);
      expect(StorageService.getMaterialRequests().length, 1);
      expect(StorageService.getTasks().length, 1);
      expect(StorageService.getInvoices().length, 1);
      expect(StorageService.getReceipts().length, 1);
      expect(StorageService.getExpenses().length, 2);
      expect(StorageService.getLabourRoll().length, 1);
      expect(StorageService.getArchivedItems().isEmpty, isTrue);

      // 5b. 30-Day Trash Cascade + Restore + Expiry Purge
      final restoredProj = StorageService.getProjects().single;
      await StorageService.trashProjectCascade(restoredProj);
      expect(StorageService.getProjects().isEmpty, isTrue);
      expect(StorageService.getLabourRoll().isEmpty, isTrue);

      final trashProjEntry = StorageService.getTrashItems()
          .firstWhere((e) => e['type'] == 'project');
      await StorageService.restoreTrashItem(
        trashProjEntry['trashId'].toString(),
      );
      expect(StorageService.getProjects().length, 1);

      // 5c. Remote empty snapshot clears last deleted/archived item on other devices
      await StorageService.applyRemoteCollection('projects', const []);
      expect(StorageService.getProjects().isEmpty, isTrue);
    },
  );
}
