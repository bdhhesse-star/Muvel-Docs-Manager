# Privacy / 개인정보 처리 안내

Muvel Docs Manager는 비공식 로컬 Windows 프로그램입니다. 운영자의 중계 서버 및 텔레메트리 기능이 없습니다.

프로그램은 사용자가 지정한 로컬 MVLE 원고를 읽고, Google OAuth로 승인한 Google Docs 문서에 제목 및 본문을 전송합니다. Google 서비스의 데이터 처리는 Google의 개인정보 처리방침에 따릅니다: https://policies.google.com/privacy

사용자의 OAuth 갱신 토큰 및 Desktop OAuth 클라이언트 정보는 Windows 사용자에 귀속되는 DPAPI로 암호화되어 설치 폴더의 `google-auth.dpapi` 파일에 저장됩니다. 작품별 설정, 탭 매핑과 실행 로그도 설치 폴더에 저장됩니다. 원고와 인증 정보는 공개 이슈, 저장소, 배포 파일에 포함하지 마세요.

프로그램이 관리하는 문서에 대한 접근을 취소하려면 Google 계정의 연결 앱에서 접근 권한을 해제할 수 있습니다. 로컬 프로그램 및 설정을 삭제해도 Google 문서는 삭제되지 않습니다. 사용자는 프로그램 폴더와 원고 파일의 백업 여부 및 삭제를 직접 제어합니다.

이 버전은 사용자가 본인의 Google Cloud OAuth 클라이언트를 설정하는 초기 베타입니다. 공식 뮤블 서비스 및 Google과 제휴하지 않습니다.
