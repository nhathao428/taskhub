class Task {
  final int taskId;
  final String title;
  final String? description;
  final String? dueDate;
  final String status;

  /// Trạng thái nhân viên xin đổi, đang chờ quản lý duyệt. null là không có yêu
  /// cầu nào. Chỉ chế độ Firebase dùng; chế độ REST luôn null.
  final String? pendingStatus;
  final int? projectId;
  final String? projectName;
  final int? assignedToId;
  final String? assignedToName;

  Task({
    required this.taskId,
    required this.title,
    this.description,
    this.dueDate,
    required this.status,
    this.pendingStatus,
    this.projectId,
    this.projectName,
    this.assignedToId,
    this.assignedToName,
  });

  factory Task.fromJson(Map<String, dynamic> json) {
    final project = json['project'] as Map<String, dynamic>?;
    final assignedTo = json['assignedTo'] as Map<String, dynamic>?;
    return Task(
      taskId: json['taskId'] as int,
      title: json['title'] as String,
      description: json['description'] as String?,
      dueDate: json['dueDate'] as String?,
      status: json['status'] as String? ?? 'pending',
      pendingStatus: json['pendingStatus'] as String?,
      projectId: project?['projectId'] as int?,
      projectName: project?['name'] as String?,
      assignedToId: assignedTo?['employeeId'] as int?,
      assignedToName: assignedTo != null
          ? '${assignedTo['firstName']} ${assignedTo['lastName']}'
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      if (description != null) 'description': description,
      if (dueDate != null) 'dueDate': dueDate,
      'status': status,
      if (pendingStatus != null) 'pendingStatus': pendingStatus,
      if (projectId != null) 'projectId': projectId,
      if (assignedToId != null) 'assignedToId': assignedToId,
    };
  }
}
