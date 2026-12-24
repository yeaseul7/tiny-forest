# 정면 플레이어 디자인 후보

정면 디자인 검토 원본과 비교용 에셋이다. 정면 디자인이 확정되어 게임용 네 방향과 작업 애니메이션으로 확장했다. 원화와 시안 이미지는 [삭제 전 원본](https://github.com/yeaseul7/tiny-forest/tree/c984770a5cbebc37910c4a968668fa7b3a176d52/assets/concepts)에 보관한다. 이 폴더의 제작 스크립트를 다시 사용할 때는 해당 원본을 같은 상대 경로에 복원한다. 정면 눈과 머리끈은 승인한 원화의 픽셀 해시로 검증한다.

- 원본: `farmer_front.png`, RGBA 32×48px. 발 중심 기준점은 `(16, 44)`다.
- 인체 높이 약 38px, 머리 약 14px로 약 2.7등신이다. 이미지 셀 전체를 신체 비율 계산에 사용하지 않는다.
- 의상: 세이지색 상의, 린넨색 가슴받이 앞치마와 주머니, 청회색 바지, 갈색 신발, 살구색 목수건.
- 밤색 머리는 좌상단 하이라이트와 곡선형 덩어리, 작은 픽셀 결로 표현한다. 눈은 1px이며 외곽은 부위별 어두운 색으로 처리한다.
- 그림자는 반투명 타원이다. 사용자의 최신 요청에 따라 이 후보의 바닥 그림자에만 알파 65·90을 허용한다. 캐릭터 본체는 완전 불투명이며 안티앨리어싱을 사용하지 않는다.
- `farmer_front_preview.png`: 8배 정수 Nearest 확대.
- `farmer_front_on_soil.png`: 기존 32px 흙 타일과 같은 픽셀 크기로 배치한 6배 확대 비교.
- `.gdignore`로 게임 임포트에서 제외한다. 기존 이동·농사·씬·SpriteFrames를 변경하지 않는다.

재생성:

```sh
/private/tmp/tiny-forest-art-env/bin/python tools/generate_character_concept.py
```

일반 환경에서는 `tools/requirements-art.txt`의 Pillow 버전을 설치한 Python을 사용한다. 런타임 의존성은 추가하지 않는다.

이 문서는 이전 코드 제작 시안의 이력이다. 위 생성 명령은 폐기되었으며 실행하지 않는다. 새 제작·교체는 상위 ASSET_SPEC.md와 최신 AGENTS.md 규칙을 따른다.
