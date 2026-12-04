/// Every screen's URL in one place.
abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const register = '/register';

  // Bottom-bar tabs
  static const home = '/home';
  static const plants = '/plants';
  static const catalog = '/catalog';
  static const chat = '/chat';

  // Pages inside a tab (the tab bar stays visible)
  static String plantDetail(int plantId) => '/plants/$plantId';
  static String catalogDetail(int catalogId) => '/catalog/$catalogId';

  // Full-screen pages opened on top of the tabs
  static const camera = '/camera';
  static String cameraForPlant(int plantId) => '/camera?plantId=$plantId';
  static String analysis(int analysisId) => '/analysis/$analysisId';
  static const recommend = '/recommend';
  static const profile = '/profile';
  static const addPlant = '/add-plant';
  static String addPlantFromCatalog(int catalogId) =>
      '/add-plant?catalogId=$catalogId';
  static String editPlant(int plantId) => '/plants/$plantId/edit';
}
