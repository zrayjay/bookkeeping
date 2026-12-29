class ChatSkill {
  const ChatSkill({
    required this.id,
    required this.name,
    required this.description,
    required this.toolNames,
  });

  final String id;
  final String name;
  final String description;
  final List<String> toolNames;
}

class ChatSkillCatalog {
  static const ledgerQuery = ChatSkill(
    id: 'ledger_query',
    name: '账本查询',
    description: '按时间、分类、商户、支付方式或金额区间统计收支，列出流水，并对比两个时期。数字由应用本地计算。',
    toolNames: ['query_ledger', 'list_transactions', 'compare_ledger'],
  );

  static const ledgerRecord = ChatSkill(
    id: 'ledger_record',
    name: '文字记账',
    description: '根据文字记一笔，也可以查找后修改或删除账单。',
    toolNames: ['record_entry', 'find_transactions', 'update_entry', 'delete_entry'],
  );

  static const assets = ChatSkill(
    id: 'assets',
    name: '资产',
    description: '查看各支付方式结余和总资产。数字由应用本地计算。',
    toolNames: ['query_assets'],
  );

  static const accounts = ChatSkill(
    id: 'accounts',
    name: '支付方式',
    description: '查看、新增、改名、删除或调整支付方式顺序。',
    toolNames: ['list_accounts', 'add_account', 'rename_account', 'delete_account', 'reorder_accounts'],
  );

  static const budget = ChatSkill(
    id: 'budget',
    name: '月预算',
    description: '查看本月预算、已花和剩余，也可以设置月预算。',
    toolNames: ['query_budget', 'set_budget'],
  );

  static const catalog = ChatSkill(
    id: 'catalog',
    name: '分类管理',
    description: '查看现有分类，也可以新增、改名、删除、调整顺序或修改分类图标。',
    toolNames: [
      'list_categories',
      'add_category',
      'rename_category',
      'delete_category',
      'reorder_categories',
      'list_category_icons',
      'set_category_icon',
    ],
  );

  static const analysis = ChatSkill(
    id: 'analysis',
    name: '分析统计',
    description: '查看年趋势和分类占比。数字由应用本地计算。',
    toolNames: ['query_year_trend', 'query_category_share'],
  );

  static const annualBills = ChatSkill(
    id: 'annual_bills',
    name: '年度账单',
    description: '按年汇总收入、支出、结余和各月账单。数字由应用本地计算。',
    toolNames: ['query_annual_bills'],
  );

  static const inbox = ChatSkill(
    id: 'inbox',
    name: '待确认',
    description: '查看、修改、确认或丢弃识别后还需要确认的账单草稿。',
    toolNames: ['list_pending_drafts', 'update_draft', 'confirm_draft', 'discard_draft'],
  );

  static const imageRecord = ChatSkill(
    id: 'image_record',
    name: '图片记账',
    description: '发送一张或多张账单截图、照片后，由应用识别并记账。一次最多 9 张。',
    toolNames: [],
  );

  static const faqs = ChatSkill(
    id: 'faqs',
    name: '常见问题',
    description: '查看、新增、修改、删除、排序常见问题，也可以恢复默认列表。',
    toolNames: ['list_faqs', 'add_faq', 'update_faq', 'delete_faq', 'reorder_faqs', 'reset_faqs'],
  );

  static const assistant = ChatSkill(
    id: 'assistant',
    name: '助手名字',
    description: '查看或修改助手名字，也可以恢复默认名字。',
    toolNames: ['get_assistant_name', 'rename_assistant', 'reset_assistant_name'],
  );

  static const recurring = ChatSkill(
    id: 'recurring',
    name: '周期账',
    description: '查看周期账和到期账单，也可以新增、修改、入账、跳过、停用或删除。',
    toolNames: [
      'list_recurring_rules',
      'list_due_recurring',
      'save_recurring_rule',
      'post_recurring',
      'skip_recurring',
      'set_recurring_enabled',
      'delete_recurring',
    ],
  );

  static const categoryBudget = ChatSkill(
    id: 'category_budget',
    name: '分类预算',
    description: '查看各支出分类的本月预算、已花和剩余，也可以设置或取消分类预算。',
    toolNames: ['query_category_budgets', 'set_category_budget'],
  );

  static const ledgerBatch = ChatSkill(
    id: 'ledger_batch',
    name: '账单整理',
    description: '按条件找出多笔账单后，批量改分类、改支付方式或删除。',
    toolNames: ['search_ledger', 'batch_recategorize', 'batch_reaccount', 'batch_delete'],
  );

  static const importHistory = ChatSkill(
    id: 'import_history',
    name: '导入记录',
    description: '查看每次导入，并撤销还没改过的账单。',
    toolNames: ['list_import_batches', 'undo_import_batch'],
  );

  static const exportCsv = ChatSkill(
    id: 'export_csv',
    name: '流水导出',
    description: '把账本流水导出成 CSV，方便用表格软件打开。',
    toolNames: ['export_ledger_csv'],
  );

  static const autoBackup = ChatSkill(
    id: 'auto_backup',
    name: '自动备份',
    description: '查看自动备份设置和本机备份，也可以改间隔或立刻备份到本机。',
    toolNames: ['query_auto_backup', 'save_auto_backup_settings', 'run_auto_backup'],
  );

  static const all = <ChatSkill>[
    ledgerQuery,
    ledgerRecord,
    assets,
    accounts,
    budget,
    catalog,
    analysis,
    annualBills,
    inbox,
    imageRecord,
    faqs,
    assistant,
    recurring,
    categoryBudget,
    ledgerBatch,
    importHistory,
    exportCsv,
    autoBackup,
  ];

  static Set<String> get allIds => {for (final skill in all) skill.id};

  static ChatSkill? find(String id) {
    for (final skill in all) {
      if (skill.id == id) return skill;
    }
    return null;
  }

  static String toolLabel(String name) {
    switch (name) {
      case 'query_ledger':
        return '查询收支';
      case 'list_transactions':
        return '列出流水';
      case 'record_entry':
        return '记一笔';
      case 'find_transactions':
        return '查找账单';
      case 'update_entry':
        return '修改账单';
      case 'delete_entry':
        return '删除账单';
      case 'query_assets':
        return '查看资产';
      case 'list_accounts':
        return '列出支付方式';
      case 'add_account':
        return '新增支付方式';
      case 'query_budget':
        return '查看预算';
      case 'set_budget':
        return '设置预算';
      case 'list_categories':
        return '列出分类';
      case 'add_category':
        return '新增分类';
      case 'list_pending_drafts':
        return '待确认账单';
      case 'compare_ledger':
        return '对比收支';
      case 'rename_account':
        return '改名支付方式';
      case 'delete_account':
        return '删除支付方式';
      case 'reorder_accounts':
        return '排序支付方式';
      case 'rename_category':
        return '改名分类';
      case 'delete_category':
        return '删除分类';
      case 'reorder_categories':
        return '排序分类';
      case 'query_year_trend':
        return '年趋势';
      case 'query_category_share':
        return '分类占比';
      case 'query_annual_bills':
        return '年度账单';
      case 'update_draft':
        return '修改草稿';
      case 'confirm_draft':
        return '确认入账';
      case 'discard_draft':
        return '丢弃草稿';
      case 'list_category_icons':
        return '列出分类图标';
      case 'set_category_icon':
        return '修改分类图标';
      case 'list_faqs':
        return '列出常见问题';
      case 'add_faq':
        return '新增常见问题';
      case 'update_faq':
        return '修改常见问题';
      case 'delete_faq':
        return '删除常见问题';
      case 'reorder_faqs':
        return '排序常见问题';
      case 'reset_faqs':
        return '恢复默认常见问题';
      case 'get_assistant_name':
        return '查看助手名字';
      case 'rename_assistant':
        return '修改助手名字';
      case 'reset_assistant_name':
        return '恢复默认助手名字';
      case 'image_record':
        return '图片记账';
      case 'list_recurring_rules':
        return '列出周期账';
      case 'list_due_recurring':
        return '列到期周期账';
      case 'save_recurring_rule':
        return '保存周期账';
      case 'post_recurring':
        return '周期账入账';
      case 'skip_recurring':
        return '跳过周期账';
      case 'set_recurring_enabled':
        return '开关周期账';
      case 'delete_recurring':
        return '删除周期账';
      case 'query_category_budgets':
        return '查看分类预算';
      case 'set_category_budget':
        return '设置分类预算';
      case 'search_ledger':
        return '搜索账单';
      case 'batch_recategorize':
        return '批量改分类';
      case 'batch_reaccount':
        return '批量改支付方式';
      case 'batch_delete':
        return '批量删除账单';
      case 'list_import_batches':
        return '列出导入记录';
      case 'undo_import_batch':
        return '撤销导入';
      case 'export_ledger_csv':
        return '导出流水';
      case 'query_auto_backup':
        return '查看自动备份';
      case 'save_auto_backup_settings':
        return '设置自动备份';
      case 'run_auto_backup':
        return '立即备份';
      default:
        return name;
    }
  }
}
