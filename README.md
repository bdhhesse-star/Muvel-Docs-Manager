# Muvel Docs Manager

뮤블에서 로컬로 저장된 원고를 작품별 Google Docs 문서 하나에 회차별 탭으로 동기화하는 **비공식 Windows 오픈소스 도구**입니다. 뮤블 서비스와 제휴하거나 뮤블 앱을 변경하지 않습니다.

> **개발 상태: 초기 베타.** Windows PowerShell 5.1 환경에서 UI와 동기화 계획을 검증했습니다. 공개 배포용의 제한된 Google 권한 및 새 문서 생성은 실제 사용자 환경에서 추가 검증이 필요합니다.

## 무엇을 할 수 있나요?

- 로컬 `.mvle` 원고가 저장된 작품 폴더 선택
- 작품별 Google Docs 한 문서 생성, 회차마다 탭 생성
- 여러 작품의 자동 동기화, 회차 추가, 변경분 반영, 중지 및 재개
- Google Docs 독립 수정 감지 및 충돌 방지
- 로컬 파일에 변경이 없는 경우 Google API 요청 생략
- Windows 작업 스케줄러에서 매시간 실행 (PC가 켜져 있고 로그인되어 있어야 합니다.)

## 설치

1. Windows 10/11에 ZIP을 다운로드하고 `Documents\MuvelDocsManager`처럼 쓰기 가능한 짧은 경로에 압축을 풉니다. 관리자 권한은 일반적인 사용에 필요하지 않습니다.
2. `Open-Manager.cmd`를 더블클릭합니다. Windows PowerShell 5.1과 .NET Framework의 Windows Forms를 사용하며, 별도 Python이나 Node.js 설치는 필요하지 않습니다.
3. 최초 **Google 연결**을 완료합니다(아래).
4. **작품 추가**를 누르고 로컬 작품의 `episodes` 폴더 또는 상위 작품 폴더를 선택합니다. 작품 제목을 확인하고 새 문서 생성을 선택합니다.
5. 회차 검증이 성공하면 작품을 자동 동기화 대상으로 활성화하고 시간당 예약을 등록합니다. `지금 동기화`, `문서 열기`, `일시 중지 / 재개`로 관리합니다.

### 처음 한 번: Google OAuth (BYO client)

이 초기 공개판은 공용 OAuth 앱이 등록되지 않았으므로 사용자가 자신의 Google Cloud Desktop OAuth 클라이언트를 발급받아야 합니다.

1. [Google Cloud Console](https://console.cloud.google.com/)에서 본인이 소유하는 프로젝트를 생성합니다.
2. [Google Docs API](https://console.cloud.google.com/apis/library/docs.googleapis.com)를 활성화합니다.
3. [Google Auth Platform](https://console.cloud.google.com/auth/overview)에서 OAuth 동의 화면을 설정합니다. 테스트 상태라면 본인의 Google 계정을 테스트 사용자로 추가합니다.
4. OAuth 범위는 `https://www.googleapis.com/auth/drive.file`을 사용합니다. [Docs API 권한 안내](https://developers.google.com/workspace/docs/api/auth).
5. [OAuth 클라이언트](https://console.cloud.google.com/auth/clients)를 Desktop app 유형으로 생성하고 JSON을 다운로드합니다.
6. 프로그램에서 **Google 연결**을 눌러 JSON을 선택하고 Google 동의를 완료합니다. 원격 서버에는 인증 정보를 보내지 않으며, 암호화된 재인증 정보는 현재 Windows 사용자에게 귀속된 `google-auth.dpapi`로 PC에 저장됩니다.

테스트 게시 상태에서는 OAuth 갱신 토큰이 7일마다 만료될 수 있습니다. Google의 게시/인증 요건은 [공식 안내](https://developers.google.com/identity/protocols/oauth2)를 참고하십시오. 공개용 공용 OAuth 프로젝트와 파일 선택기(Google Picker)는 향후 개선 항목입니다. 기존 문서 연결은 현재 OAuth 클라이언트에 그 문서에 대한 개별 접근 권한이 이미 있을 때만 가능합니다. URL을 입력하는 것만으로 권한이 부여되지는 않습니다.

## 데이터 및 안전성

- 프로그램은 뮤블에서 이미 로컬에 내려받은 `.mvle` 파일만 읽습니다. 뮤블 로그인, 서버 API 호출, 앱 변경은 하지 않습니다.
- 원고는 사용자가 선택한 Google Docs에 직접 전송합니다. 중간 서버, 분석 서비스, ChatGPT API를 사용하지 않습니다.
- 허용된 Google Docs만 접근하도록 `drive.file` 권한을 사용합니다.
- 인증 토큰, 로그, 매핑, 로컬 파일 경로는 설치 폴더의 런타임 데이터입니다. 소스 저장소나 공개 배포 ZIP에 포함시키지 마세요.
- 자동 작성보다 원고 보존을 우선합니다. 연결된 회차 ID·탭 ID·순서가 다르거나, 빈 회차/비본문 회차/지원하지 않는 블록이 발견되거나, Google Docs 측에서 별도로 수정이 발생하면 해당 작품을 중단하고 로그를 기록합니다.
- 지원 블록: `describe`, `divider`. 다른 블록 종류는 지원하지 않습니다. 삭제된 로컬 회차를 Google Docs에서 자동 삭제하지 않습니다.
- 뮤블의 오토플로터/내보내기로 MVLE 원고가 최신 상태여야 합니다. 프로그램이 뮤블 서버에서 최신 원고를 가져오지는 않습니다.
- 원고와 Google Docs의 별도 백업을 유지하는 것을 추천합니다.

## 제거

작품별 예약을 중지한 뒤 Windows 작업 스케줄러에서 `MuvelDocsManager-Public-Hourly`를 삭제하거나 다음 명령을 실행합니다.

```powershell
schtasks.exe /Delete /TN MuvelDocsManager-Public-Hourly /F
```

Google 계정의 연결 앱에서 권한을 해제할 수 있습니다. 프로그램 폴더의 개인 데이터와 인증 파일은 사용자가 직접 관리합니다. 기존 Google Docs 문서는 삭제하지 않습니다.

## 개발 및 테스트

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Test-Engine.ps1
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -STA -File .\Manager.ps1 -SmokeTest
```

`Test-Engine.ps1`은 실제 Google 계정이나 원고에 접근하지 않고 가상 원고와 문서로 테스트합니다. 버그를 보고할 때 원고 본문, OAuth JSON, 토큰, 문서 ID 등은 제거해주세요. 코드는 PowerShell 스크립트만으로 구성되어 있어 검토와 수정이 가능합니다.

## Roadmap

- 공용 OAuth 앱 및 Google Picker를 통한 간편 인증
- Windows 설치/제거 프로그램, 자동 업데이트 및 코드 서명
- 더 다양한 MVLE 블록 지원
- 추가 통합 테스트 및 다중 사용자 베타 검증

## License

MIT. See [LICENSE](LICENSE).
