/// Centralized English string labels & plain-word mappings for Assist Interiors.
class AppStrings {
  static const Map<String, String> _englishLabels = {
    'Upload BOQ': 'Upload Material List',
    'Add Invoice': 'New Invoice',
    'Add Amendment': 'New Change Request',
    'PROJECT TIMELINE SPREADSHEET': 'EXCEL TIMELINE FILE',
  };

  /// Returns the normalized English string for [text].
  static String tr(String text) {
    final trimmed = text.trim();
    return _englishLabels[text] ?? _englishLabels[trimmed] ?? text;
  }

  // Navigation & Tabs
  static const String tabHub = 'Hub';
  static const String tabSales = 'Sales';
  static const String tabDesign = 'Design';
  static const String tabProjects = 'Projects';
  static const String tabMaterials = 'Materials';
  static const String tabAmendments = 'Change Requests';
  static const String tabAccounts = 'Accounts';
  static const String tabTeam = 'Team';
  static const String tabMore = 'More';

  // Actions & Buttons
  static const String projectsPortfolio = 'Projects';
  static const String updateProgress = 'Update Progress';
  static const String markAsDelayed = 'Mark Delayed';
  static const String revertToOnTrack = 'Revert to On Track';
  static const String editProjectDetails = 'Edit Project Details';
  static const String cancel = 'Cancel';
  static const String save = 'Save';
  static const String delete = 'Delete';
  static const String close = 'Close';
  static const String submit = 'Submit';
  static const String newTask = '+ New Task';
  static const String createInvoice = 'Create Invoice';
  static const String financialCommitment = 'FINANCIAL COMMITMENT';
  static const String complete = 'COMPLETE';
  static const String hideStages = 'Hide Stages';
  static const String addStage = 'Add Stage';

  // Statuses
  static const String statusOnTrack = 'On Track';
  static const String statusDelayed = 'Delayed';
  static const String statusCompleted = 'Completed';
  static const String statusDesignPlanning = 'Design and Planning';
  static const String all = 'All';
  static const String pending = 'Pending';
  static const String done = 'Done';
  static const String urgent = 'Urgent';
  static const String high = 'High';
  static const String medium = 'Medium';
  static const String low = 'Low';

  // Metrics & Headers
  static const String activeSites = 'Active Sites';
  static const String contractValue = 'Contract Value';
  static const String averageProgress = 'Average Progress';
  static const String handovers = 'Upcoming Handovers';
  static const String tasksAndMilestones = 'Tasks';
  static const String dueThisWeek = 'Due This Week';
  static const String noProjectsListed = 'No Projects Listed';
}
