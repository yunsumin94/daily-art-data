#!/usr/bin/env python3
"""시즌 1·2 무변경 가드 (2026-12-29 시즌 1 · 2027-01-01 시즌 2 확장)

12/30 60점 이어붙이기(`daily-art.json` = 시즌 1 30점 + 시즌 2 30점)를 하기 전에
"기존 시즌 1 30점은 한 글자도 바뀌지 않는다"를 자동으로 확인합니다.
2027-01-01 데일리 디벨롭 승인(제안 1 ⓐ)으로 같은 무변경 가드를 **시즌 2 30점
(`artworks[30:60]`, 2027-01-02 ~ 2027-01-31, NO.31~60)** 까지 확장했습니다.

GPT(Claire-GPT-Agent) 검토(2026-12-29) 합의를 그대로 반영했습니다.

1. 직렬화 규칙을 이 파일에 **명시 고정**합니다 —
   UTF-8 · `sort_keys=True` · `separators=(",", ":")` · `ensure_ascii=False`
   (`canonical_bytes()` 하나만 씁니다). 키 순서·공백·개행이 달라도 같은 값이 나오게
   정규화한 뒤 해시하므로, 포매터가 파일을 다시 써도 내용이 같으면 통과합니다.
   (앱 서명은 원문 바이트 `daily-art.json` 을 대상으로 하므로 서명 검증은
   `validate_project.check_signing` 이 따로 봅니다.)
2. 앵커를 두 겹으로 비교합니다 — 시즌마다
   ① 그 시즌 배열 전체의 정규화 SHA-256 (`*_ARTWORKS_SHA256`, 2027-01-01 실측)
      · 시즌 1 `artworks[:30]`  `bb0eea24…d735`
      · 시즌 2 `artworks[30:60]` `dd6a4426…4f61`
   ② 레코드 30개 각각의 정규화 SHA-256 (`*_RECORD_SHA256`) + 핵심 필드 비교
      (`*_KEY_FIELDS` — day · artwork_id · genre · title · creator · 연도 · 출처 URL · 라이선스 · 대표 이미지)
3. `range.start` 와 각 시즌 NO.1~30 날짜 연속성(하루 1점)을 확인합니다.
   시즌 2 뒤에 시즌 3 를 이어 붙여도 이 가드는 `artworks[30:60]` 구간만 봅니다
   (`range.end` 는 시즌이 늘 때마다 바뀌므로 가드가 고정하지 않습니다 — 그 검사는
   `validate_project.py` 의 `DATA_COVERAGE_END` 몫입니다).
4. 변이(mutation) 자기 검사 — 시즌 1·2 항목의 글자 1개를 바꾼 사본을 가드가 반드시 실패시켜야
   합니다(`mutation_selftest`). `validate_project.py` 가 매 실행마다 이 검사를 함께 돌립니다.

의도적인 과거 시즌 변경은 별도 승인 아래 이 파일의 앵커를 새로 계산해 교체해야 하며, 그냥 지워지지 않습니다.
실행: `python3 ios/tools/season1_guard.py [daily-art.json 경로]` → 현재 시즌 1·2 구간의 앵커 출력
"""

from __future__ import annotations

import copy
import dataclasses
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

# 시즌 2 30점 앵커 (2027-01-01 확장 · main 38555aa 실측)
SEASON2_START_INDEX = 30
SEASON2_COUNT = 30
SEASON2_RANGE_START = "2027-01-02"
SEASON2_RANGE_END = "2027-01-31"

# 시즌 2 30점 배열 전체 — canonical_bytes(artworks[30:60]) 의 SHA-256 (2027-01-01 실측, main 38555aa)
SEASON2_ARTWORKS_SHA256 = "dd6a44265b08dffb51a55076938683749f5413efa98ed9c62cf3e38b14fd4f61"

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


# 시즌 2 NO.31~60 순서의 artwork_id · 레코드별 정규화 SHA-256 · 핵심 필드 (2027-01-01 실측, main 38555aa)
SEASON2_ORDER = [
    "cleveland-1997.148",
    "met-65397",
    "gongu-13216448",
    "gongu-13216263",
    "gongu-13364846",
    "gongu-13216329",
    "met-39888",
    "gongu-13363976",
    "cleveland-1918.472",
    "cleveland-1987.187",
    "cleveland-1989.87",
    "met-438417",
    "met-441933",
    "met-436839",
    "met-56915",
    "cleveland-2006.4",
    "met-263157",
    "met-204758",
    "cleveland-2011.172",
    "cleveland-1984.7",
    "cleveland-1980.141",
    "met-270389",
    "cleveland-1946.354",
    "cleveland-1993.28",
    "cleveland-1942.51",
    "wikisource-han-yongun-nimui-chimmuk",
    "cleveland-2025.17",
    "cleveland-1964.295",
    "wikisource-iyuksa-jeoljeong",
    "wikisource-kim-youngrang-moran",
]

SEASON2_RECORD_SHA256 = {
    "cleveland-1997.148": "fee4a7275fff7c6d77b495e9a2f5d9679c8f410ab826de3f2a9484c7708bb6b9",
    "met-65397": "4a3fb62a60d79351eec9e5de0c18ac5b9678100673ef9a165454cad2b6d86081",
    "gongu-13216448": "ce9fd127ffe867ee1043ffcb9dbdc535b7d229e2d84132bea55d5b778cc0ed4e",
    "gongu-13216263": "6a9510f892725053df89b10af4ec33f775efcc2ed15dbe6e214bb29e22fe1a3c",
    "gongu-13364846": "8ae64be20cc0a723c4a124c2d54baf50b0877dc51566e53f220859ecc9eb1ef3",
    "gongu-13216329": "b9f80810dd221400951cb29788649e316de23eab1cfaba95427437a2a4f695c9",
    "met-39888": "262e8f99e34ee74b0387df0054b90451c5891eba326f3cc8eef669dc93f4ca10",
    "gongu-13363976": "887c563c62c23c7c17d09db2ea6f6c6b00224f3d909a505809343ee953f5af89",
    "cleveland-1918.472": "a1ec61f15d7ee03ff8afbb5e6c4734d3fb2a70782876840c988ed7843e10d2a1",
    "cleveland-1987.187": "f6e9be2453e391434611480f4db3a79082dc50a000c21c3fb8ad409589be587e",
    "cleveland-1989.87": "1184459b3783b1d70f295a4e7ca842cd97767cc4128ffc4e859866e36afce94d",
    "met-438417": "3d8c183a38dd0787fa3aff1687e31e82bd8514a5275c1a6647d00fbcb80a081e",
    "met-441933": "b8d5719569619ffbf5af1fcb9029314a5ff81cca8789a2e44d71061e59afa986",
    "met-436839": "77395be3468d4c24c6b9adf3d5549b6efeaf07f48e59ffa3897405004df56065",
    "met-56915": "7227582217b72b8bff8ba74bcff57653f7fb91b5a7014c41df79fbcef1f49624",
    "cleveland-2006.4": "6e447ee2bbd50ab047fff0fc710deeb050cbda60966917c8c13803570c3ebfc5",
    "met-263157": "ae935ef9856f195c41504da8febff50597e21917ed8cfb1d05f02e7e957e5f8f",
    "met-204758": "847e1a3194d07bfeac4ff7cde75c4b01677868512109b84f2ec8883e180f7874",
    "cleveland-2011.172": "2df5cd8eba6660a1875cdc4a4fc7b0761c8432ce3dc33145e2ca59e8a2e5b8fb",
    "cleveland-1984.7": "0f6c4011530c41977996ad9fccf7f98f9e88fb81ff2207f9b3c65f27fd4e565f",
    "cleveland-1980.141": "aa668a53760ade28c13e6d7cad8e95d9ec6abc4d856b8a5f3f5dcb6936de92ad",
    "met-270389": "39e94bb82a8fd47684474649a69105e2b98e7a71f10a3411fb3e6c39f1cb3251",
    "cleveland-1946.354": "67038a88f239b167343dc8f18d4680efae2ae6a3b7f28ae8c68463e36c602a50",
    "cleveland-1993.28": "06111d2eb89dbae1b8424b3deb7abbeb9e1c30319cba78e4fcd01bc9c9058036",
    "cleveland-1942.51": "b592a88f6f9a5d7fa41e6c39a9abda2ccef84daa569c523933f9a001d01f623d",
    "wikisource-han-yongun-nimui-chimmuk": "a76833d3b7e92159ac25b91c12f84bbd3cb0c745ad07e78adab95e8eab7eb1a9",
    "cleveland-2025.17": "c88917b9749f5ae6d59e6c30a61622e7d19c41d0e203e3e3a972864b96cb24e9",
    "cleveland-1964.295": "23cc608d1e3e3af42253fa3cc1c5aa7f8ab284305eb22f2713ea8aca86539ece",
    "wikisource-iyuksa-jeoljeong": "8fcc1001c0a17dbd599388fb2eebe00aa33877143c64f783b6c4481d55b8b2a1",
    "wikisource-kim-youngrang-moran": "ad5f649f5e32732cfc0b4d7be4144ead7ab9779353622314ead00481a06c4b8a",
}

SEASON2_KEY_FIELDS = [
    ('2027-01-02', 'cleveland-1997.148', 'painting', '호랑이 가족도', '작가 미상 (조선 19세기 말)', 1850, 1899, 'https://clevelandart.org/art/1997.148', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1997.148/1997.148_print.jpg'),
    ('2027-01-03', 'met-65397', 'sculpture', '반가사유상', '작가 미상 (7세기 중엽, 삼국시대)', 636, 670, 'https://www.metmuseum.org/art/collection/search/65397', 'CC0 1.0 (Public Domain)', 'https://images2.metmuseum.org/CRDImages/as/original/DT11140.jpg'),
    ('2027-01-04', 'gongu-13216448', 'painting', '씨름', '김홍도 (1745?~1806)', 1750, 1799, 'https://gongu.copyright.or.kr/gongu/wrt/wrt/view.do?wrtSn=13216448', 'Public Domain (작가 보호기간 만료) · 이미지 CC BY 4.0 (출처 표시, 변경 시 표시)', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/a2ca300b8b85fa4ab14f7e5fac5818139624516c/images/gongu/13216448/full.jpg'),
    ('2027-01-05', 'gongu-13216263', 'painting', '초충도 — 수박과 들쥐', '전(傳) 신사임당 (1504~1551)', 1500, 1599, 'https://gongu.copyright.or.kr/gongu/wrt/wrt/view.do?wrtSn=13216263', 'Public Domain (작가 보호기간 만료) · 이미지 CC BY 4.0 (출처 표시, 변경 시 표시)', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/a2ca300b8b85fa4ab14f7e5fac5818139624516c/images/gongu/13216263/full.jpg'),
    ('2027-01-06', 'gongu-13364846', 'painting', '인왕제색도', '정선 (1676~1759)', 1751, 1751, 'https://gongu.copyright.or.kr/gongu/wrt/wrt/view.do?wrtSn=13364846', 'Public Domain (작가 보호기간 만료) · 이미지: 자유이용 만료(보호기간 만료) 등록물', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/a2ca300b8b85fa4ab14f7e5fac5818139624516c/images/gongu/13364846/full.jpg'),
    ('2027-01-07', 'gongu-13216329', 'painting', '귀시도', '김득신 (1754~1822)', 1750, 1799, 'https://gongu.copyright.or.kr/gongu/wrt/wrt/view.do?wrtSn=13216329', 'Public Domain (작가 보호기간 만료) · 이미지: 자유이용 만료(보호기간 만료) 등록물', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/a2ca300b8b85fa4ab14f7e5fac5818139624516c/images/gongu/13216329/full.jpg'),
    ('2027-01-08', 'met-39888', 'painting', '기러기 지는 모래톱(노안도)', '작가 미상 (조선 15세기 말~16세기 초)', 1467, 1533, 'https://www.metmuseum.org/art/collection/search/39888', 'CC0 1.0 (Public Domain)', 'https://images2.metmuseum.org/CRDImages/as/original/DT6930.jpg'),
    ('2027-01-09', 'gongu-13363976', 'painting', '경주의 산곡에서', '이인성 (1912~1950)', 1935, 1935, 'https://gongu.copyright.or.kr/gongu/wrt/wrt/view.do?wrtSn=13363976', 'Public Domain (작가 보호기간 만료) · 이미지: 자유이용 만료(보호기간 만료) 등록물', 'https://raw.githubusercontent.com/yunsumin94/daily-art-data/a2ca300b8b85fa4ab14f7e5fac5818139624516c/images/gongu/13363976/full.jpg'),
    ('2027-01-10', 'cleveland-1918.472', 'sculpture', '청자 상감 연꽃·갈대무늬 매병', '작가 미상 (고려 14세기)', 1300, 1399, 'https://clevelandart.org/art/1918.472', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1918.472/1918.472_print.jpg'),
    ('2027-01-11', 'cleveland-1987.187', 'painting', '한림제설도', '김시 (金禔, 1524~1593)', 1584, 1584, 'https://clevelandart.org/art/1987.187', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1987.187/1987.187_print.jpg'),
    ('2027-01-12', 'cleveland-1989.87', 'painting', '월하주행도', '작가 미상 (조선 17세기)', 1600, 1699, 'https://clevelandart.org/art/1989.87', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1989.87/1989.87_print.jpg'),
    ('2027-01-13', 'met-438417', 'painting', '달을 바라보는 두 남자', '카스파르 다비트 프리드리히 (Caspar David Friedrich, 1774–1840)', 1825, 1830, 'https://www.metmuseum.org/art/collection/search/438417', 'CC0 1.0 (Public Domain)', 'https://images2.metmuseum.org/CRDImages/ep/original/DP-31997-001-NEW.jpg'),
    ('2027-01-14', 'met-441933', 'painting', '달빛, 스트란가데 30번지', '빌헬름 함메르쇠이 (Vilhelm Hammershøi, 1864–1916)', 1900, 1906, 'https://www.metmuseum.org/art/collection/search/441933', 'CC0 1.0 (Public Domain)', 'https://images2.metmuseum.org/CRDImages/ep/original/DP273105.jpg'),
    ('2027-01-15', 'met-436839', 'painting', '회개하는 막달라 마리아', '조르주 드 라 투르 (Georges de La Tour, 1593–1652)', 1635, 1645, 'https://www.metmuseum.org/art/collection/search/436839', 'CC0 1.0 (Public Domain)', 'https://images2.metmuseum.org/CRDImages/ep/original/DP-27910-001.jpg'),
    ('2027-01-16', 'met-56915', 'painting', '저녁 눈, 가나바라', '우타가와 히로시게 (Utagawa Hiroshige, 1797–1858)', 1833, 1834, 'https://www.metmuseum.org/art/collection/search/56915', 'CC0 1.0 (Public Domain)', 'https://images2.metmuseum.org/CRDImages/as/original/DP109333.jpg'),
    ('2027-01-17', 'cleveland-2006.4', 'photo', '연못에 비친 겨울 나무', '윌리엄 헨리 폭스 탤벗 (William Henry Fox Talbot, 1800–1877)', 1841, 1842, 'https://clevelandart.org/art/2006.4', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/2006.4/2006.4_print.jpg'),
    ('2027-01-18', 'met-263157', 'photo', '달', '존 애덤스 휘플 (John Adams Whipple, 1822–1891)', 1857, 1860, 'https://www.metmuseum.org/art/collection/search/263157', 'CC0 1.0 (Public Domain)', 'https://images2.metmuseum.org/CRDImages/ph/original/DP-15797-003.jpg'),
    ('2027-01-19', 'met-204758', 'sculpture', '메두사의 머리를 든 페르세우스', '안토니오 카노바 (Antonio Canova, 1757–1822)', 1804, 1806, 'https://www.metmuseum.org/art/collection/search/204758', 'CC0 1.0 (Public Domain)', 'https://images2.metmuseum.org/CRDImages/es/original/DP249451.jpg'),
    ('2027-01-20', 'cleveland-2011.172', 'photo', '달 사진: 코페르니쿠스–케플러–아리스타르쿠스', '모리스 뢰비·피에르 앙리 퓌죄 (Maurice Loewy & Pierre Henri Puiseaux)', 1896, 1896, 'https://clevelandart.org/art/2011.172', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/2011.172/2011.172_print.jpg'),
    ('2027-01-21', 'cleveland-1984.7', 'sculpture', '수월관음 (물과 달의 관음)', '작가 미상 (중국, 오대~송 900–1100)', 900, 1100, 'https://clevelandart.org/art/1984.7', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1984.7/1984.7_print.jpg'),
    ('2027-01-22', 'cleveland-1980.141', 'photo', '겨울 풍경', '클래런스 H. 화이트 (Clarence H. White, 1871–1925)', 1895, 1905, 'https://clevelandart.org/art/1980.141', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1980.141/1980.141_print.jpg'),
    ('2027-01-23', 'met-270389', 'photo', '대운하의 밤 풍경, 베네치아', '카를로 나야 (Carlo Naya, 1816–1882)', 1873, 1877, 'https://www.metmuseum.org/art/collection/search/270389', 'CC0 1.0 (Public Domain)', 'https://images2.metmuseum.org/CRDImages/ph/original/DP-13004-001.jpg'),
    ('2027-01-24', 'cleveland-1946.354', 'sculpture', '디아나', '오거스터스 생고댕 (Augustus Saint-Gaudens, 1848–1907)', 1899, 1899, 'https://clevelandart.org/art/1946.354', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1946.354/1946.354_print.jpg'),
    ('2027-01-25', 'cleveland-1993.28', 'photo', '제목 없음 (겨울 풍경)', '윌리엄 B. 포스트 (William B. Post, 1857–1925)', 1895, 1905, 'https://clevelandart.org/art/1993.28', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1993.28/1993.28_print.jpg'),
    ('2027-01-26', 'cleveland-1942.51', 'sculpture', '잠든 엔디미온', '아고스티노 코르나키니 (Agostino Cornacchini, 1686–1754)', 1716, 1716, 'https://clevelandart.org/art/1942.51', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1942.51/1942.51_print.jpg'),
    ('2027-01-27', 'wikisource-han-yongun-nimui-chimmuk', 'literature', '님의 침묵', '한용운 (1879~1944)', 1926, 1926, 'https://ko.wikisource.org/wiki/%EB%8B%98%EC%9D%98_%EC%B9%A8%EB%AC%B5/%EB%8B%98%EC%9D%98_%EC%B9%A8%EB%AC%B5', 'Public Domain (저자 사후 70년 경과 — 1944년 사망, 1962-12-31 이전 사망으로 사후 50년 만료)', None),
    ('2027-01-28', 'cleveland-2025.17', 'photo', '겨울의 해돋이', '피터 헨리 에머슨 (Peter Henry Emerson, 1856–1936)', 1890, 1891, 'https://clevelandart.org/art/2025.17', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/2025.17/2025.17_print.jpg'),
    ('2027-01-29', 'cleveland-1964.295', 'sculpture', '겨울', '필리포 파로디의 화실 (Circle of Filippo Parodi, 1630–1702)', 1700, 1725, 'https://clevelandart.org/art/1964.295', 'CC0 1.0 (Public Domain)', 'https://openaccess-cdn.clevelandart.org/1964.295/1964.295_print.jpg'),
    ('2027-01-30', 'wikisource-iyuksa-jeoljeong', 'literature', '절정', '이육사 (1904~1944)', 1939, 1940, 'https://ko.wikisource.org/wiki/%EC%A0%88%EC%A0%95', 'Public Domain (저자 사후 70년 경과 — 1944년 사망, 1962-12-31 이전 사망으로 사후 50년 만료)', None),
    ('2027-01-31', 'wikisource-kim-youngrang-moran', 'literature', '모란이 피기까지는', '김영랑 (1903~1950)', 1934, 1934, 'https://ko.wikisource.org/wiki/%EC%98%81%EB%9E%91%EC%8B%9C%EC%A7%91/%EB%AA%A8%EB%9E%80%EC%9D%B4_%ED%94%BC%EA%B8%B0%EA%B9%8C%EC%A7%80%EB%8A%94', 'Public Domain (저자 사후 70년 경과 — 1950년 사망, 1962-12-31 이전 사망으로 사후 50년 만료)', None),
]


@dataclasses.dataclass(frozen=True)
class SeasonAnchor:
    """한 시즌 구간의 무변경 앵커 — 배열 전체 해시 · 레코드별 해시 · 핵심 필드 · 날짜 범위."""

    season: int
    label: str
    start_index: int
    count: int
    range_start: str
    range_end: str
    artworks_sha256: str
    order: tuple[str, ...]
    record_sha256: dict[str, str]
    key_fields: tuple
    checks_range_start: bool = False


SEASON1_ANCHOR = SeasonAnchor(
    season=1,
    label="시즌 1",
    start_index=0,
    count=SEASON1_COUNT,
    range_start=SEASON1_RANGE_START,
    range_end=SEASON1_RANGE_END,
    artworks_sha256=SEASON1_ARTWORKS_SHA256,
    order=tuple(SEASON1_ORDER),
    record_sha256=dict(SEASON1_RECORD_SHA256),
    key_fields=tuple(SEASON1_KEY_FIELDS),
    checks_range_start=True,
)

SEASON2_ANCHOR = SeasonAnchor(
    season=2,
    label="시즌 2",
    start_index=SEASON2_START_INDEX,
    count=SEASON2_COUNT,
    range_start=SEASON2_RANGE_START,
    range_end=SEASON2_RANGE_END,
    artworks_sha256=SEASON2_ARTWORKS_SHA256,
    order=tuple(SEASON2_ORDER),
    record_sha256=dict(SEASON2_RECORD_SHA256),
    key_fields=tuple(SEASON2_KEY_FIELDS),
    checks_range_start=False,
)

# 무변경으로 지켜야 하는 고정 시즌 목록 (순서대로 접두에 이어 붙는 구조)
ANCHORED_SEASONS: tuple[SeasonAnchor, ...] = (SEASON1_ANCHOR, SEASON2_ANCHOR)


def canonical_bytes(value) -> bytes:
    """정규화 직렬화 — 유일한 기준. UTF-8 / sort_keys=True / separators=(",", ":") / ensure_ascii=False."""
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")


def normalized_sha256(value) -> str:
    return hashlib.sha256(canonical_bytes(value)).hexdigest()


def expected_day(index: int) -> str:
    """NO.(index+1) 의 기대 날짜 — 2026-12-03 부터 하루씩 (시즌 1 기준, 기존 API 유지)."""
    start = datetime.date.fromisoformat(SEASON1_RANGE_START)
    return (start + datetime.timedelta(days=index)).isoformat()


def expected_day_for(anchor: SeasonAnchor, offset: int) -> str:
    """anchor 시즌의 offset 번째(0부터) 기대 날짜 — 시즌 시작일부터 하루씩."""
    start = datetime.date.fromisoformat(anchor.range_start)
    return (start + datetime.timedelta(days=offset)).isoformat()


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


def check_season_preserved(dataset: dict, anchor: SeasonAnchor) -> list[str]:
    """한 시즌 구간(anchor)의 무변경 검사 — 문제 목록을 돌려줍니다(빈 목록 = 통과).

    dataset 은 그 시즌을 포함하는 만큼의 작품이 있어야 합니다. 뒤에 다음 시즌이 더 붙어 있어도
    이 함수는 anchor.start_index 부터 anchor.count 점 구간만 봅니다.
    """
    problems: list[str] = []
    artworks = dataset.get("artworks") if isinstance(dataset, dict) else None
    if not isinstance(artworks, list):
        return ["daily-art.json artworks 가 목록이 아닙니다"]
    end_index = anchor.start_index + anchor.count
    if len(artworks) < end_index:
        return [
            f"작품 수 {len(artworks)} < {anchor.label} {anchor.count}점(끝 위치 {end_index}) — "
            f"{anchor.label} {anchor.count}점이 온전히 없습니다"
        ]

    segment = artworks[anchor.start_index:end_index]
    label = anchor.label

    if anchor.checks_range_start:
        data_range = dataset.get("range") or {}
        if data_range.get("start") != anchor.range_start:
            problems.append(
                f"range.start {data_range.get('start')!r} 가 {label} 시작일 {anchor.range_start!r} 와 다릅니다"
            )

    digest = normalized_sha256(segment)
    if digest != anchor.artworks_sha256:
        problems.append(
            f"{label} {anchor.count}점 정규화 SHA-256 이 앵커와 다릅니다 — "
            f"실제 {digest} / 기대 {anchor.artworks_sha256} ({label} {anchor.count}점 무변경 원칙 위반)"
        )

    for offset, record in enumerate(segment):
        slot_no = anchor.start_index + offset + 1
        if not isinstance(record, dict):
            problems.append(f"{label} NO.{slot_no:02d} 레코드가 객체가 아닙니다")
            continue
        expected_id = anchor.order[offset]
        expected = expected_day_for(anchor, offset)
        day = (record.get("schedule") or {}).get("day")
        if day != expected:
            problems.append(
                f"{label} NO.{slot_no:02d} schedule.day {day!r} 가 기대 날짜 {expected!r} 와 다릅니다"
            )
        artwork_id = record.get("artwork_id")
        if artwork_id != expected_id:
            problems.append(
                f"{label} NO.{slot_no:02d} artwork_id {artwork_id!r} 가 기대 {expected_id!r} 와 다릅니다"
            )

        record_digest = normalized_sha256(record)
        anchor_digest = anchor.record_sha256.get(expected_id)
        if record_digest != anchor_digest:
            problems.append(
                f"{label} NO.{slot_no:02d} ({expected_id}) 레코드 해시가 앵커와 다릅니다 — "
                f"실제 {record_digest} / 기대 {anchor_digest}"
            )

        actual_fields = record_key_fields(record)
        expected_fields = anchor.key_fields[offset]
        if actual_fields != expected_fields:
            diffs = [
                f"{name}: {actual!r} != {expected!r}"
                for name, actual, expected in zip(KEY_FIELD_NAMES, actual_fields, expected_fields)
                if actual != expected
            ]
            problems.append(
                f"{label} NO.{slot_no:02d} ({expected_id}) 핵심 필드가 달라졌습니다 — " + "; ".join(diffs)
            )

    return problems


def check_season1_preserved(dataset: dict) -> list[str]:
    """시즌 1 30점 접두 보존 검사 — 문제 목록을 돌려줍니다(빈 목록 = 통과).

    dataset 은 30점(시즌 1 단독) 또는 60점(시즌 2 이어붙이기) 어느 쪽이어도 됩니다.
    시즌 1 은 항상 artworks[:30] 접두로 있어야 합니다.
    """
    return check_season_preserved(dataset, SEASON1_ANCHOR)


def check_season2_preserved(dataset: dict) -> list[str]:
    """시즌 2 30점(NO.31~60, 2027-01-02 ~ 2027-01-31) 보존 검사.

    · 시즌 1 단독 30점 데이터(아직 시즌 2 없음)는 통과합니다.
    · 30점을 넘겼는데 60점에 못 미치면 시즌 2 가 중간에 끊긴 것이므로 실패합니다.
    · 60점 이상이면 artworks[30:60] 구간만 앵커와 대조합니다(뒤에 시즌 3 가 붙어도 무관).
    """
    artworks = dataset.get("artworks") if isinstance(dataset, dict) else None
    if not isinstance(artworks, list):
        return ["daily-art.json artworks 가 목록이 아닙니다"]
    if len(artworks) <= SEASON2_START_INDEX:
        return []
    if len(artworks) < SEASON2_START_INDEX + SEASON2_COUNT:
        return [
            f"작품 수 {len(artworks)} — 시즌 2 NO.31~60 {SEASON2_COUNT}점이 중간에 끊겼습니다 "
            f"(기대 {SEASON2_START_INDEX + SEASON2_COUNT}점 이상)"
        ]
    return check_season_preserved(dataset, SEASON2_ANCHOR)


def check_all_seasons_preserved(dataset: dict) -> list[str]:
    """고정 시즌 전체(시즌 1 → 시즌 2) 보존 검사 — 문제 목록(빈 목록 = 통과)."""
    problems = check_season1_preserved(dataset)
    problems.extend(check_season2_preserved(dataset))
    return problems


def mutation_selftest(dataset: dict) -> list[str]:
    """변이 자기 검사 — 시즌 1·2 를 한 글자라도 바꾼 사본을 가드가 반드시 잡아야 통과합니다.

    실패(문제) 목록을 돌려줍니다. 빈 목록이면 모든 변이를 검출했고 원본은 통과했다는 뜻입니다.
    """
    failures: list[str] = []

    base = check_all_seasons_preserved(dataset)
    if base:
        return ["기준선 실패 — 원본 데이터가 시즌 1·2 가드를 통과하지 못합니다: " + "; ".join(base[:3])]

    artworks = dataset.get("artworks") or []
    has_season2 = len(artworks) >= SEASON2_START_INDEX + SEASON2_COUNT

    def expect_detected(label: str, mutated: dict) -> None:
        if not check_all_seasons_preserved(mutated):
            failures.append(f"변이 검사 실패 — '{label}' 변이를 시즌 1·2 가드가 잡지 못했습니다")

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

    # 7) 정상 확장 — 시즌 2 가 온전한 데이터 뒤에 다음 시즌 항목을 붙인 모양은 통과해야 한다
    if has_season2:
        extended = copy.deepcopy(dataset)
        extra = copy.deepcopy(dataset["artworks"][-1])
        extra["schedule"]["day"] = (
            datetime.date.fromisoformat(SEASON2_RANGE_END) + datetime.timedelta(days=1)
        ).isoformat()
        extra["artwork_id"] = "synthetic-season3-selftest"
        extended["artworks"].append(extra)
        extended["range"]["end"] = extra["schedule"]["day"]
        if check_all_seasons_preserved(extended):
            failures.append("정상 확장 실패 — 고정 시즌 접두 뒤에 항목을 이어 붙인 데이터를 가드가 거부합니다")

        # 8) 시즌 2 NO.31 제목 1글자 변형 — 시즌 2 앵커 확장의 핵심 변이
        mutated = copy.deepcopy(dataset)
        s2_title = mutated["artworks"][30]["title"]
        mutated["artworks"][30]["title"] = s2_title[:-1] + ("X" if s2_title[-1] != "X" else "Y")
        expect_detected("시즌 2 NO.31 title 1글자", mutated)

        # 9) 시즌 2 NO.45 출처 URL 1글자 (레코드 해시·핵심 필드)
        mutated = copy.deepcopy(dataset)
        s2_url = mutated["artworks"][44]["source"]["object_url"]
        mutated["artworks"][44]["source"]["object_url"] = s2_url[:-1] + ("0" if not s2_url.endswith("0") else "1")
        expect_detected("시즌 2 NO.45 source.object_url 1글자", mutated)

        # 10) 시즌 2 날짜 하루 밀기
        mutated = copy.deepcopy(dataset)
        mutated["artworks"][30]["schedule"]["day"] = "2027-01-03"
        expect_detected("시즌 2 NO.31 날짜 +1일", mutated)

        # 11) 시즌 2 첫 두 칸 순서 교환
        mutated = copy.deepcopy(dataset)
        mutated["artworks"][30], mutated["artworks"][31] = mutated["artworks"][31], mutated["artworks"][30]
        expect_detected("시즌 2 NO.31·32 순서 교환", mutated)

        # 12) 시즌 2 마지막 항목 누락 (59점 — 시즌 2 가 중간에 끊김)
        mutated = copy.deepcopy(dataset)
        mutated["artworks"] = mutated["artworks"][:59]
        expect_detected("시즌 2 마지막 항목 누락(59점)", mutated)

        # 13) 시즌 2 중간 누락 (45점)
        mutated = copy.deepcopy(dataset)
        mutated["artworks"] = mutated["artworks"][:45]
        expect_detected("시즌 2 중간 누락(45점)", mutated)

    return failures


def _default_dataset_path() -> pathlib.Path:
    return pathlib.Path(__file__).resolve().parent.parent.parent / "daily-art.json"


def _print_anchor(label: str, anchor: SeasonAnchor, segment: list) -> None:
    digest = normalized_sha256(segment)
    print(f"{label} {anchor.count}점 정규화 SHA-256: {digest}")
    print(f"앵커 일치: {digest == anchor.artworks_sha256}")
    mismatched = [
        anchor.start_index + offset + 1
        for offset, record in enumerate(segment)
        if normalized_sha256(record) != anchor.record_sha256.get(anchor.order[offset])
    ]
    print(f"레코드별 해시 불일치: {mismatched or '없음'}")


def main(argv: list[str] | None = None) -> int:
    argv = sys.argv[1:] if argv is None else argv
    path = pathlib.Path(argv[0]) if argv else _default_dataset_path()
    dataset = json.loads(path.read_text(encoding="utf-8"))
    artworks = dataset.get("artworks") or []
    print(f"dataset: {path} ({len(artworks)}점, range {dataset.get('range')})")
    if len(artworks) >= SEASON1_ANCHOR.start_index + SEASON1_ANCHOR.count:
        _print_anchor("시즌 1", SEASON1_ANCHOR, artworks[:SEASON1_COUNT])
    if len(artworks) >= SEASON2_START_INDEX + SEASON2_COUNT:
        _print_anchor("시즌 2", SEASON2_ANCHOR, artworks[SEASON2_START_INDEX:SEASON2_START_INDEX + SEASON2_COUNT])
    problems = check_all_seasons_preserved(dataset)
    if problems:
        print("시즌 1·2 가드 실패:")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    mutations = mutation_selftest(dataset)
    if mutations:
        print("변이 자기 검사 실패:")
        for failure in mutations:
            print(f"  - {failure}")
        return 1
    labels = "시즌 1·2" if len(artworks) >= SEASON2_START_INDEX + SEASON2_COUNT else "시즌 1"
    print(f"OK — {labels} 보존 가드 통과 (변이 검사 포함)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
