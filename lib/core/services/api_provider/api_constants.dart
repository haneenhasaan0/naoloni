class ApiConstants {
  static String baseUrl="http://10.115.100.14:5078/api/";
  static String login="Login/Login";
  static String getFleetStaff="user/search";
  static String tripDetails="/Trip/Search";
  /// تفاصيل رحلة واحدة برقمها (Id_Search): tripStatus / startDate / endDate.
  static String tripById = "Trip/SearchById";
  /// كل العربيات في يوم (TripDate): vehicleTripJson = العربية عليها رحلة شغالة.
  static String searchTripTipper = "Tippers/SearchTripTipper";
  /// حفظ صف العربية في شاشة الـ Tipper (form-data: TipperJson = [صف]): منه "وصل التحميل" (Arrive1/2).
  static String saveTipper = "Tippers/SaveTipper";
  /// بدء رحلة (form-data): MissionProjectId + VehicleId + DriverId + TrailerId.
  static String tripAdd = "Trip/Add";
  /// تعديل رحلة (form-data): منه بتتسجّل الحالة (TripStatusLogJson)، زي "بداية رحلة".
  static String tripEdit = "Trip/Edit";
  /// صفوف العربيات جوه المشروع (ProjectIdSearch): الـ id = MissionProjectAssignmentId.
  static String missionProjectAssignments = "Trip/GetMissionProjectAssignments";
  /// مشاريع المأموريات (الـ id = MissionProjectId). السيرفر بيتجاهل ProjectIdSearch.
  static String missionProjectSearch = "MissionProject/Search";
  static String driverDetails = "Driver/Search";
  static String vehicleDetails = "Vehicle/Search";
  static String rfrVehicleDetails = "RFR/Search";
  /// أوامر الشغل في الورشة (Workshop RFR): Active / Closed.
  static String workshopWorkOrder = "WorkShopWorkOrder/Search";
  static String rfrDetails = "RFR/GetDropdownData";
  static String rfrCreation = "RFR/Add";
  static String skippedRfrByVehicle = "RFR/GetSkippedRFRByVehicleId";
  static String casualMission = "/Driver/SaveCasualMission";
  /// تسجيل الموبايل (رقم الموظف + FCM token) عشان يوصله إشعار تغيّر حالة الـ RFR.
  static String registerRfrPush = "PushNotification/SendRFRStatusChangeNotification";
  static String deleteCasualMission = "/Driver/DeleteCasualMission";
  static String vehicleList = "/Driver/GetDropdownData";
  static String refreshToken = "Login/RefreshToken";
  static String freeDriver = "MissionHeader/GetFreeDriver";
  /// مأمورية العربية: سواقين + مقطورة (بيرجع driverName1/2 و trailerPlateNumber).
  static String missionByVehicle = "RFR/GetMissionByVehicleId";
  static String employeeNoExist = "Driver/EmployeeNoExist";
  static String driverSearchByEmployeeNo = "Driver/SearchByEmployeeNo";
  static String searchAttendanceSubsistence = "Driver/SearchAttendanceSubsistence";
  /// تبويب Payroll في FMS: كل السواقين في الفترة (بنفلتر على رقم الموظف).
  static String searchSalary = "Driver/SearchSalary";
  /// أنواع الحضور (P, D, M...) وفيها `wage` = قيمة اليوم الواحد لكل نوع.
  static String attendanceStatusSearch = "AttendanceStatus/Search";
  /// إعلانات شؤون العاملين للسواقين: Trip/GetNews/{tenantName}
  static String news = "Trip/GetNews";
  /// اسم الـ tenant: السيرفر مابيستخدمهوش (أي حروف بترجّع نفس الإعلانات).
  static String newsTenant = "Sky";
}
