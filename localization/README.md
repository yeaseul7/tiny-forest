# 게임 문구 번역

한국어는 원문을 사용하며 `ko.po`로 로캘만 등록한다. 설정 화면에서는 `TranslationServer.get_loaded_locales()`로 등록된 언어를 조회할 수 있다. 영어는 `en.po`, 중국어 간체는 `zh_CN.po`, 일본어는 `ja.po`에서 관리한다. Godot이 시작할 때 시스템 로캘에 맞는 번역을 읽으며 지원 언어에 해당하지 않으면 한국어 원문을 사용한다.

- 문구를 추가하거나 변경할 때 세 PO 파일에 같은 한국어 원문을 `msgid`로 등록하고 각 언어의 번역을 `msgstr`에 쓴다. 같은 원문이 다른 뜻으로 쓰이면 Godot의 번역 문맥을 지정한다.
- 씬의 고정 라벨은 Godot의 자동 번역을 사용한다. 코드에서 이름·수량·시간을 조합할 때는 원문과 품목명을 각각 번역한 후 값을 넣는다. 예를 들어 `tr("보유 %d개") % amount`를 사용한다. 문장에 필요한 공백·줄바꿈과 서식 지정자를 확인한다.
- 품목 ID, 레시피 ID, 계절 ID와 저장 데이터는 언어에 관계없이 같은 값을 사용한다. 향후 설정에서 언어를 바꾸려면 `TranslationServer.set_locale(code)`를 호출한 뒤, 이미 열려 있는 화면의 동적 목록·문장을 해당 화면의 갱신 경로로 다시 표시한다.

## 언어별 글꼴

게임을 열거나 언어를 전환하면 [글꼴 설정](../features/ui/locale_fonts.gd)이 농장 테마의 본문·강조·제목에 해당 언어의 글꼴을 연결한다. 일반 레이블은 기본 글꼴을 상속하고 큰 제목에는 `PageTitle`, 나무 명패의 큰 제목에는 `WoodHeading`을 사용한다. 줄표와 빼기 기호에는 함께 배포한 갈무리11을 보조 글꼴로 사용한다. 새 글꼴의 배포 라이선스는 [글꼴 폴더](../assets/fonts)에 포함한다.

| 배포 글꼴 | 적용 언어 | 원본과 라이선스 |
|---|---|---|
| 갈무리11·갈무리11 Bold·갈무리14 | 한국어와 보조 기호 | [갈무리](https://github.com/quiple/galmuri) · [OFL](../assets/fonts/Galmuri-OFL.txt) |
| PixelMplus12 Regular·Bold (2013.0602) | 일본어 | [PixelMplus](https://github.com/itouhiro/PixelMplus) · [M+ FONT LICENSE](../assets/fonts/PixelMplus-LICENSE.txt) |
| Fusion Pixel 12px Proportional (2026.11.10) | 중국어 간체·영어 | [Fusion Pixel](https://github.com/TakWolf/fusion-pixel-font) · [OFL 및 원본 글꼴 라이선스](../assets/fonts/FusionPixel-licenses) |

## 검증

`Godot --headless --path . --script res://tests/test_localization.gd`로 번역 누락, 자리표시자, 날짜 조합을 검사한다. 화면 검수에는 `Godot --path . --language ko`에서 언어 코드를 바꿔 사용한다. 한국어 문구를 직접 대조하는 기존 테스트는 `--language ko`로 실행한다.

`tests/test_locale_fonts.gd`는 실행 중인 같은 씬에서 언어를 전환해 본문·강조·제목의 실제 글꼴과 번역 문자 지원 범위를 확인한다.
