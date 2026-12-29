#!/usr/bin/env python3
"""시즌 1 30점 무변경 가드 (2026-12-29 · 12/29 데일리 디벨롭 승인 제안 2 ⓐ)

12/30 60점 이어붙이기(`daily-art.json` = 시즌 1 30점 + 시즌 2 30점)를 하기 전에
"기존 시즌 1 30점은 한 글자도 바뀌지 않는다"를 자동으로 확인합니다.
GPT(Claire-GPT-Agent) 검토(2026-12-29) 합의를 그대로 반영했습니다.

1. 직렬화 규칙을 이 파일에 **명시 고정**합니다 —
   UTF-8 · `sort_keys=True` · `separators=(",", ":")` · `ensure_ascii=False`
   (`canonical_bytes()` 하나만 씁니다). 키 순서·공백·개행이 달라도 같은 값이 나오게
   정규화한 뒤 해시하므로, 포매터가 파일을 다시 써도 내용이 같으면 통과합니다.
   (앱 서명은 원문 바이트 `daily-art.json` 을 대상으로 하므로 서명 검증은
   `validate_project.check_signing` 이 따로 봅니다.)
2. 앵커를 두 겹으로 비교합니다 —
   ① 시즌 1 30점 배열 전체의 정규화 SHA-256 (`SEASON1_ARTWORKS_SHA256`, 2026-12-29 실측 · `a2ca300` 기준)
   ② 레코드 30개 각각의 정규화 SHA-256 (`SEASON1_RECORD_SHA256`) + 핵심 필드 비교
      (`SEASON1_KEY_FIELDS` — day · artwork_id · genre · title · creator · 연도 · 출처 URL · 라이선스 · 대표 이미지)
3. `range.start` 와 NO.1~30 날짜 연속성(2026-12-03 ~ 2027-01-01, 하루 1점)을 확인합니다.
4. 변이(mutation) 자기 검사 — 시즌 1 항목의 글자 1개를 바꾼 사본을 가드가 반드시 실패시켜야
   합니다(`mutation_selftest`). `validate_project.py` 가 매 실행마다 이 검사를 함께 돌립니다.

의도적인 시즌 1 변경은 별도 승인 아래 이 파일의 앵커를 새로 계산해 교체해야 하며, 그냥 지워지지 않습니다.
실행: `python3 ios/tools/season1_guard.py [daily-art.json 경로]` → 현재 시즌 1 접두 30점의 앵커 출력
"""

from __future__ import annotations

import copy
import datetime
import hashlib
import json
import pathlib
import sys

SEASON1_COUNT = 30
SEASON1_RANGE_START = "2026-12-03"
SEASON1_RANGE_END = "2027-01-01"

# 시즌 1 30점 배열 전체 — canonical_bytes(artworks[:30]) 의 SHA-256 (2026-12-29 실측, main a2ca300)
SEASON1_ARTWORKS_SHA256 = "bb0eea24790006bbf1fecb5a2ccb02ffd132271f16f992e657ccdb9e61d4d735"

# 시즌 1 NO.1~30 순서의 artwork_id
SEASON1_ORDER = [
    "met-436535",
    "aic-66315",
    "wikisource-seosi",
    "aic-56905",
    "met-204812",
    "wikisource-dickinson-chariot",
    "met-436532",
    "met-437881",
    "met-700109",
    "met-196439",
    "wikisource-jindallaekkot",
    "met-435878",
    "met-267426",
    "met-205459",
    "met-437658",
    "wikisource-blake-tyger",
    "met-39799",
    "met-191811",
    "wikisource-dongbaekkkot",
    "commons-lange-migrant-mother",
    "met-12127",
    "aic-45838",
    "wikisource-rossetti-midwinter",
    "aic-60126",
    "met-436485",
    "met-208018",
    "aic-126485",
    "aic-81545",
    "wikisource-tennyson-bells",
    "wikisource-browning-spring",
]

# artwork_id → canonical_bytes(record) SHA-256 (레코드별 정규화 해시)
SEASON1_RECORD_SHA256 = {
    "met-436535": "1ff49ec4ee9553e420ab31e219ac1a901fa635e4c5b05d862457275fd7bb1c2a",
    "aic-66315": "df5ab31beeffb8ae9b0b57df5ed31d92d4d591af6c3ac92c261f21de44eb2a42",
    "wikisource-seosi": "871a26de581276bf2e97e0b69097c7181341216a35798c763e33b69f7a11f9fc",
    "aic-56905": "4550d3029e4cbca2a08da3ca2f34fd925bde3c0b6ad8b36b6004db716b21e770",
    "met-204812": "4131bf85c37b5620ce786f4d0dc5b6ee54acc0f1242ca2f7c0d0f39b6178a2c9",
    "wikisource-dickinson-chariot": "204cd6309f2a7ce7e660903fbb6b2f5d17bd12f7883213e301aee65053ca823c",
    "met-436532": "bf14cba8abaf241a66a6aa23c67a4098759687b0e8621b28bcfef567d795bda3",
    "met-437881": "e067fd0825942764c1ebb3ce5d804fd15b2579ee15cdddcdf078931d94b74f14",
    "met-700109": "6d8a0d2eca87ae99c3168e9cf9163ed52c3952ceb2cba0f9ba77bceae2090fb0",
    "met-196439": "e967dec053f78cf3654feb79839a6a28a5b6b0b364b4abd78fa783c8d9b128b9",
    "wikisource-jindallaekkot": "f5798748c696b90a95af8fe9d5c8a9b6ecdfbbe3a4dc30d446aef1c8dd2b0040",
    "met-435878": "2cf53ddce2b52828af75328bb569ff6951c6e6ee3692ae41f3b0347aeb575546",
    "met-267426": "539364997efc7488a32afa45aca9c497ddb669889719e81926b18f9aa8935e34",
    "met-205459": "c3b929d62bf27be24efb4a1723170f221f7245b6a0a8629e9955531ccf364021",
    "met-437658": "a1043351313fac4d5121dd87a3056032062905c7bdbb90373d7beafff256dcd8",
    "wikisource-blake-tyger": "6e2bd1d7964b5642cc3bbf1622e55835ba89caa1f00e5518ba0c4db9bdc0e958",
    "met-39799": "e7733b63b2018daff3ef4a70974a6821d02ecdf062a533897899aaacd4582d54",
    "met-191811": "af0d783d32521a93bc2cedc7598261eeb2ab67f48e8674906a8ef3e782f4f80a",
    "wikisource-dongbaekkkot": "2372c95f8166def31c5880204e7a6d1eae08f9711b5a5ddfe0ac0a06927a3d63",
    "commons-lange-migrant-mother": "a33457c23ab390d6495a6e049e67131e35bf681b56d9378253584d6019977efd",
    "met-12127": "2e334c0d3e924cb527a313e93d5fde02e0a7adbe6daa994cc6e8eb75f5aa03aa",
    "aic-45838": "deea170c93efaf0cb855b59f58fd2fe4497acda5134405ec73432ccfd79508a8",
    "wikisource-rossetti-midwinter": "b30f7b449beabbf8d7a0fa77ae54d41f8d8da06d010aa115a2b1589f7aec44c0",
    "aic-60126": "b93abc4246da63ac7954813d54f38805fcc4f708c0601f3569792b931b853fa1",
    "met-436485": "a623932754c2a2a329d569554f888ac14cb3852cd8d48bc96ebeb2d104e0a11e",
    "met-208018": "b1202e2725a4c65eaff734b5bf6e57d7de39069b694064dd1155423993a6a344",
    "aic-126485": "354e380b9894c4d9ea57d697954921906a11707b9f3fa61de57410443a9559fe",
    "aic-81545": "f456c6cbd8580074d9656161584643c3f3d0df1c65fc6917b2032962ff08e0d0",
    "wikisource-tennyson-bells": "99c9f3a434a01a9a36204d59eb99a728aedb3b23feb8c39f29ef45069c4160d3",
    "wikisource-browning-spring": "6c3fcce34404284d66cea6667eb3112117d2851516aecc423f9aa851408aa928",
}

# 핵심 필드 대조표:
# (day, artwork_id, genre, title, creator, date_start, date_end, source.object_url, source.license, image.full or None)
SEASON1_KEY_FIELDS = [
    ('2026-12-03', 'met-436535', 'painting', '밀밭과 사이프러스', '빈센트 반 고흐 (Vincent van Gogh)', 1889, 1889, 'https://www.metmuseum.org/art/collection/search/436535', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/ep/original/DP-42549-001.jpg'),
    ('2026-12-04', 'aic-66315', 'photo', '플래티런 빌딩', '알프레드 스티글리츠 (Alfred Stieglitz)', 1903, 1903, 'https://www.artic.edu/artworks/66315/the-flatiron', 'CC0 1.0 (Public Domain)', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/08bb29deac39d916439808b3c0070527553a9019/images/artic/e9bddf43-8c16-7a8d-a59b-858909c8cad9/full.jpg'),
    ('2026-12-05', 'wikisource-seosi', 'literature', '서시', '윤동주', 1941, 1941, 'https://ko.wikisource.org/wiki/%ED%95%98%EB%8A%98%EA%B3%BC%20%EB%B0%94%EB%9E%8C%EA%B3%BC%20%EB%B3%84%EA%B3%BC%20%EC%8B%9C%20%281948%EB%85%84%29/%EC%84%9C%EC%8B%9C', 'Public Domain (저자 사후 70년 경과, 2016년 만료)', None),
    ('2026-12-06', 'aic-56905', 'painting', '녹턴: 청색과 금색 — 사우샘프턴 해협', '제임스 맥닐 휘슬러 (James McNeill Whistler)', 1872, 1872, 'https://www.artic.edu/artworks/56905/nocturne-blue-and-gold-southampton-water', 'CC0 1.0 (Public Domain)', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/08bb29deac39d916439808b3c0070527553a9019/images/artic/50034c7f-ce51-00f1-430e-a6f7efc233fc/full.jpg'),
    ('2026-12-07', 'met-204812', 'sculpture', '우골리노와 그의 아들들', '장바티스트 카르포 (Jean-Baptiste Carpeaux)', 1865, 1867, 'https://www.metmuseum.org/art/collection/search/204812', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/es/original/DP247545.jpg'),
    ('2026-12-08', 'wikisource-dickinson-chariot', 'literature', '죽음이 나를 데리러 왔다 (마차)', '에밀리 디킨슨 (Emily Dickinson)', 1863, 1863, 'https://en.wikisource.org/wiki/Poems%20%28Dickinson%29/The%20Chariot', 'Public Domain (저자 사후 70년 경과) / 한국어 번역: 피클', None),
    ('2026-12-09', 'met-436532', 'painting', '밀짚모자를 쓴 자화상', '빈센트 반 고흐 (Vincent van Gogh)', 1887, 1887, 'https://www.metmuseum.org/art/collection/search/436532', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/ep/original/DT1502_cropped2.jpg'),
    ('2026-12-10', 'met-437881', 'painting', '물주전자를 든 젊은 여인', '요하네스 베르메르 (Johannes Vermeer)', 1662, 1662, 'https://www.metmuseum.org/art/collection/search/437881', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/ep/original/DP353257.jpg'),
    ('2026-12-11', 'met-700109', 'photo', '움직이는 동물의 자세', '에드워드 마이브리지 (Eadweard Muybridge)', 1879, 1881, 'https://www.metmuseum.org/art/collection/search/700109', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/ph/original/DP-2597-211.jpg'),
    ('2026-12-12', 'met-196439', 'sculpture', '열네 살의 작은 무희', '에드가 드가 (Edgar Degas)', 1881, 1922, 'https://www.metmuseum.org/art/collection/search/196439', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/es/original/DP-14939-001.jpg'),
    ('2026-12-13', 'wikisource-jindallaekkot', 'literature', '진달래꽃', '김소월', 1922, 1922, 'https://ko.wikisource.org/wiki/%EC%A7%84%EB%8B%AC%EB%9E%98%EA%BD%83_(%EC%8B%9C%EC%A7%91)/%EC%A7%84%EB%8B%AC%EB%9E%98%EA%BD%83', 'Public Domain (PD-old-70, 저자 사후 70년 경과)', None),
    ('2026-12-14', 'met-435878', 'painting', '생트빅투아르 산', '폴 세잔 (Paul Cézanne)', 1902, 1906, 'https://www.metmuseum.org/art/collection/search/435878', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/ep/original/77J_045R2M.jpg'),
    ('2026-12-15', 'met-267426', 'photo', '줄리아 잭슨', '줄리아 마거릿 카메론 (Julia Margaret Cameron)', 1867, 1867, 'https://www.metmuseum.org/art/collection/search/267426', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/ph/original/DT1121.jpg'),
    ('2026-12-16', 'met-205459', 'sculpture', '볼테르', '장앙투안 우동 (Jean-Antoine Houdon)', 1778, 1778, 'https://www.metmuseum.org/art/collection/search/205459', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/es/original/ES7495.jpg'),
    ('2026-12-17', 'met-437658', 'painting', '그랑드자트 섬의 일요일 오후 (습작)', '조르주 쇠라 (Georges Seurat)', 1884, 1884, 'https://www.metmuseum.org/art/collection/search/437658', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/ep/original/DP259921.jpg'),
    ('2026-12-18', 'wikisource-blake-tyger', 'literature', '호랑이', '윌리엄 블레이크 (William Blake)', 1794, 1794, 'https://en.wikisource.org/wiki/Songs_of_Innocence_and_of_Experience_(1826)/Songs_of_Experience/The_Tyger', 'Public Domain (저자 사후 70년 경과, 1897년 만료) / 한국어 번역: 피클', None),
    ('2026-12-19', 'met-39799', 'painting', '가나가와 앞바다의 큰 파도', '가쓰시카 호쿠사이 (Katsushika Hokusai)', 1830, 1832, 'https://www.metmuseum.org/art/collection/search/39799', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/as/original/DP141042.jpg'),
    ('2026-12-20', 'met-191811', 'sculpture', '생각하는 사람', '오귀스트 로댕 (Auguste Rodin)', 1880, 1910, 'https://www.metmuseum.org/art/collection/search/191811', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/es/original/DP-13618-012.jpg'),
    ('2026-12-21', 'wikisource-dongbaekkkot', 'literature', '동백꽃', '김유정', 1936, 1936, 'https://ko.wikisource.org/wiki/%EB%8F%99%EB%B0%B1%EA%BD%83', 'Public Domain (PD-old-70, 저자 사후 70년 경과)', None),
    ('2026-12-22', 'commons-lange-migrant-mother', 'photo', '이주민의 어머니', '도로시아 랭 (Dorothea Lange)', 1936, 1936, 'https://commons.wikimedia.org/wiki/File:Migrant_Mother_(LOC_fsa.8b29516).jpg', "Public Domain (미국 연방정부 저작물, LOC 'No known restrictions on publication')", 'https://commons.wikimedia.org/wiki/Special:FilePath/Migrant_Mother_%28LOC_fsa.8b29516%29.jpg?width=1200'),
    ('2026-12-23', 'met-12127', 'painting', '마담 X', '존 싱어 사전트 (John Singer Sargent)', 1883, 1884, 'https://www.metmuseum.org/art/collection/search/12127', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/ad/original/DP-29006-001.jpg'),
    ('2026-12-24', 'aic-45838', 'painting', '루브시엔의 눈', '카미유 피사로 (Camille Pissarro)', 1870, 1870, 'https://www.artic.edu/artworks/45838/snow-at-louveciennes', 'CC0 1.0 (Public Domain)', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/08bb29deac39d916439808b3c0070527553a9019/images/artic/d4e43d76-594b-ce65-c1a3-45c865624f70/full.jpg'),
    ('2026-12-25', 'wikisource-rossetti-midwinter', 'literature', '황량한 한겨울', '크리스티나 로제티 (Christina Rossetti)', 1872, 1872, 'https://en.wikisource.org/wiki/In_the_Bleak_Midwinter', 'Public Domain (저자 사후 70년 경과) / 한국어 번역: 피클', None),
    ('2026-12-26', 'aic-60126', 'photo', '보름달', '네이선 W. 피즈 (Nathan W. Pease)', 1850, 1874, 'https://www.artic.edu/artworks/60126/full-moon', 'CC0 1.0 (Public Domain)', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/08bb29deac39d916439808b3c0070527553a9019/images/artic/3dc3ed9f-d8b5-8ebc-d9b8-3de9d497c7a3/full.jpg'),
    ('2026-12-27', 'met-436485', 'painting', '바니타스 정물', '야크프 데 헤인 2세 (Jacques de Gheyn II)', 1603, 1603, 'https://www.metmuseum.org/art/collection/search/436485', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/ep/original/DP143209.jpg'),
    ('2026-12-28', 'met-208018', 'sculpture', '시간의 신이 있는 시계', '알베르-에르네스트 카리에르-벨뢰즈 (Albert-Ernest Carrier-Belleuse)', 1863, 1863, 'https://www.metmuseum.org/art/collection/search/208018', 'CC0 1.0 (Public Domain)', 'https://images.metmuseum.org/CRDImages/es/original/DT6720.jpg'),
    ('2026-12-29', 'aic-126485', 'photo', '구름 낀 하늘, 지중해', '귀스타브 르 그레 (Gustave Le Gray)', 1857, 1857, 'https://www.artic.edu/artworks/126485/cloudy-sky-mediterranean-sea', 'CC0 1.0 (Public Domain)', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/08bb29deac39d916439808b3c0070527553a9019/images/artic/03911f46-250d-79f7-5cbb-37cfabc37c09/full.jpg'),
    ('2026-12-30', 'aic-81545', 'painting', '밀더미 — 노을, 눈', '클로드 모네 (Claude Monet)', 1890, 1891, 'https://www.artic.edu/artworks/81545/stacks-of-wheat-sunset-snow-effect', 'CC0 1.0 (Public Domain)', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/08bb29deac39d916439808b3c0070527553a9019/images/artic/be0d3e50-a600-6f33-ea8f-16a34d892442/full.jpg'),
    ('2026-12-31', 'wikisource-tennyson-bells', 'literature', '울려라, 거친 종이여', '앨프리드 테니슨 (Alfred, Lord Tennyson)', 1850, 1850, 'https://en.wikisource.org/wiki/In_Memoriam_(Tennyson)/Canto_104', 'Public Domain (저자 사후 70년 경과) / 한국어 번역: 피클', None),
    ('2027-01-01', 'wikisource-browning-spring', 'literature', '한 해는 봄에 있고', '로버트 브라우닝 (Robert Browning)', 1841, 1841, 'https://en.wikisource.org/wiki/Pippa_Passes', 'Public Domain (저자 사후 70년 경과) / 한국어 번역: 피클', None),
]

KEY_FIELD_NAMES = (
    "schedule.day", "artwork_id", "genre", "title", "creator", "date_start", "date_end",
    "source.object_url", "source.license", "image.full",
)


def canonical_bytes(value) -> bytes:
    """정규화 직렬화 — 유일한 기준. UTF-8 / sort_keys=True / separators=(",", ":") / ensure_ascii=False."""
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")


def normalized_sha256(value) -> str:
    return hashlib.sha256(canonical_bytes(value)).hexdigest()


def expected_day(index: int) -> str:
    """NO.(index+1) 의 기대 날짜 — 2026-12-03 부터 하루씩."""
    start = datetime.date.fromisoformat(SEASON1_RANGE_START)
    return (start + datetime.timedelta(days=index)).isoformat()


def record_key_fields(record: dict) -> tuple:
    source = record.get("source") or {}
    image = record.get("image") or {}
    return (
        (record.get("schedule") or {}).get("day"),
        record.get("artwork_id"),
        record.get("genre"),
        record.get("title"),
        record.get("creator"),
        record.get("date_start"),
        record.get("date_end"),
        source.get("object_url"),
        source.get("license"),
        image.get("full") if isinstance(image, dict) else None,
    )


def check_season1_preserved(dataset: dict) -> list[str]:
    """시즌 1 30점 접두 보존 검사 — 문제 목록을 돌려줍니다(빈 목록 = 통과).

    dataset 은 30점(시즌 1 단독) 또는 60점(시즌 2 이어붙이기) 어느 쪽이어도 됩니다.
    시즌 1 은 항상 artworks[:30] 접두로 있어야 합니다.
    """
    problems: list[str] = []
    artworks = dataset.get("artworks") if isinstance(dataset, dict) else None
    if not isinstance(artworks, list):
        return ["daily-art.json artworks 가 목록이 아닙니다"]
    if len(artworks) < SEASON1_COUNT:
        return [f"작품 수 {len(artworks)} < 시즌 1 {SEASON1_COUNT}점 — 시즌 1 접두가 없습니다"]

    prefix = artworks[:SEASON1_COUNT]

    data_range = dataset.get("range") or {}
    if data_range.get("start") != SEASON1_RANGE_START:
        problems.append(
            f"range.start {data_range.get('start')!r} 가 시즌 1 시작일 {SEASON1_RANGE_START!r} 와 다릅니다"
        )

    digest = normalized_sha256(prefix)
    if digest != SEASON1_ARTWORKS_SHA256:
        problems.append(
            "시즌 1 30점 정규화 SHA-256 이 앵커와 다릅니다 — "
            f"실제 {digest} / 기대 {SEASON1_ARTWORKS_SHA256} (시즌 1 30점 무변경 원칙 위반)"
        )

    for index, record in enumerate(prefix):
        if not isinstance(record, dict):
            problems.append(f"시즌 1 NO.{index + 1:02d} 레코드가 객체가 아닙니다")
            continue
        expected_id = SEASON1_ORDER[index]
        expected = expected_day(index)
        day = (record.get("schedule") or {}).get("day")
        if day != expected:
            problems.append(
                f"시즌 1 NO.{index + 1:02d} schedule.day {day!r} 가 기대 날짜 {expected!r} 와 다릅니다"
            )
        artwork_id = record.get("artwork_id")
        if artwork_id != expected_id:
            problems.append(
                f"시즌 1 NO.{index + 1:02d} artwork_id {artwork_id!r} 가 기대 {expected_id!r} 와 다릅니다"
            )

        record_digest = normalized_sha256(record)
        anchor = SEASON1_RECORD_SHA256.get(expected_id)
        if record_digest != anchor:
            problems.append(
                f"시즌 1 NO.{index + 1:02d} ({expected_id}) 레코드 해시가 앵커와 다릅니다 — "
                f"실제 {record_digest} / 기대 {anchor}"
            )

        actual_fields = record_key_fields(record)
        expected_fields = SEASON1_KEY_FIELDS[index]
        if actual_fields != expected_fields:
            diffs = [
                f"{name}: {actual!r} != {expected!r}"
                for name, actual, expected in zip(KEY_FIELD_NAMES, actual_fields, expected_fields)
                if actual != expected
            ]
            problems.append(
                f"시즌 1 NO.{index + 1:02d} ({expected_id}) 핵심 필드가 달라졌습니다 — " + "; ".join(diffs)
            )

    return problems


def mutation_selftest(dataset: dict) -> list[str]:
    """변이 자기 검사 — 시즌 1을 한 글자라도 바꾼 사본을 가드가 반드시 잡아야 통과합니다.

    실패(문제) 목록을 돌려줍니다. 빈 목록이면 모든 변이를 검출했고 원본은 통과했다는 뜻입니다.
    """
    failures: list[str] = []

    base = check_season1_preserved(dataset)
    if base:
        return ["기준선 실패 — 원본 데이터가 시즌 1 가드를 통과하지 못합니다: " + "; ".join(base[:3])]

    def expect_detected(label: str, mutated: dict) -> None:
        if not check_season1_preserved(mutated):
            failures.append(f"변이 검사 실패 — '{label}' 변이를 시즌 1 가드가 잡지 못했습니다")

    # 1) 시즌 1 첫 항목 제목 1글자 변형 (GPT 합의 최소 1건 — 반드시 실패해야 함)
    mutated = copy.deepcopy(dataset)
    title = mutated["artworks"][0]["title"]
    replacement = "X" if title[-1] != "X" else "Y"
    mutated["artworks"][0]["title"] = title[:-1] + replacement
    expect_detected("시즌 1 NO.01 title 1글자", mutated)

    # 2) 레코드 해시·핵심 필드 어느 쪽으로도 잡는지 (출처 URL 1글자)
    mutated = copy.deepcopy(dataset)
    url = mutated["artworks"][14]["source"]["object_url"]
    mutated["artworks"][14]["source"]["object_url"] = url[:-1] + ("0" if not url.endswith("0") else "1")
    expect_detected("시즌 1 NO.15 source.object_url 1글자", mutated)

    # 3) 날짜 하루 밀기 (연속성)
    mutated = copy.deepcopy(dataset)
    mutated["artworks"][5]["schedule"]["day"] = "2026-12-07"
    expect_detected("시즌 1 NO.06 날짜 +1일", mutated)

    # 4) 순서 뒤바꾸기
    mutated = copy.deepcopy(dataset)
    mutated["artworks"][0], mutated["artworks"][1] = mutated["artworks"][1], mutated["artworks"][0]
    expect_detected("시즌 1 NO.01·02 순서 교환", mutated)

    # 5) range.start 변경
    mutated = copy.deepcopy(dataset)
    mutated["range"]["start"] = "2026-12-04"
    expect_detected("range.start 변경", mutated)

    # 6) 시즌 1 항목 삭제 (30점 접두가 29점)
    mutated = copy.deepcopy(dataset)
    mutated["artworks"] = mutated["artworks"][:29]
    expect_detected("시즌 1 마지막 항목 누락(29점)", mutated)

    # 7) 정상 확장 — 뒤에 31번째 항목을 붙인 60점 모양은 통과해야 한다
    extended = copy.deepcopy(dataset)
    extra = copy.deepcopy(dataset["artworks"][-1])
    extra["schedule"]["day"] = "2027-01-02"
    extra["artwork_id"] = "synthetic-season2-selftest"
    extended["artworks"].append(extra)
    extended["range"]["end"] = "2027-01-02"
    if check_season1_preserved(extended):
        failures.append("정상 확장 실패 — 시즌 1 접두 뒤에 항목을 이어 붙인 데이터를 가드가 거부합니다")

    return failures


def _default_dataset_path() -> pathlib.Path:
    return pathlib.Path(__file__).resolve().parent.parent.parent / "daily-art.json"


def main(argv: list[str] | None = None) -> int:
    argv = sys.argv[1:] if argv is None else argv
    path = pathlib.Path(argv[0]) if argv else _default_dataset_path()
    dataset = json.loads(path.read_text(encoding="utf-8"))
    artworks = dataset.get("artworks") or []
    print(f"dataset: {path} ({len(artworks)}점, range {dataset.get('range')})")
    if len(artworks) >= SEASON1_COUNT:
        prefix = artworks[:SEASON1_COUNT]
        print(f"시즌 1 30점 정규화 SHA-256: {normalized_sha256(prefix)}")
        print(f"앵커 일치: {normalized_sha256(prefix) == SEASON1_ARTWORKS_SHA256}")
        mismatched = [i + 1 for i, r in enumerate(prefix) if normalized_sha256(r) != SEASON1_RECORD_SHA256.get(SEASON1_ORDER[i])]
        print(f"레코드별 해시 불일치: {mismatched or '없음'}")
    problems = check_season1_preserved(dataset)
    if problems:
        print("시즌 1 가드 실패:")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    mutations = mutation_selftest(dataset)
    if mutations:
        print("변이 자기 검사 실패:")
        for failure in mutations:
            print(f"  - {failure}")
        return 1
    print("OK — 시즌 1 30점 보존 가드 통과 (변이 검사 포함)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
