# DockerizeIssacSimRTC

NVIDIA Isaac Sim을 **WebRTC 스트리밍**(헤드리스 렌더링) 모드로 구동하는 Docker 컨테이너 구성.

## 목적

- Isaac Sim 5.1.0을 헤드리스로 띄우고 브라우저에서 WebRTC로 원격 접속해 GUI를 사용한다.
- **GPU 1장에만 고정**해 GPU 사용량을 격리한다(다른 GPU는 보호).
- 컨테이너가 죽거나 에러로 종료되면 **자동 재시작**한다.
- 캐시·에셋·설정·데이터를 호스트에 **bind mount**해서 컨테이너를 재생성해도 상태가 유지된다.

## 빠른 시작

```bash
# 1) (최초 1회) 데이터 디렉터리 준비 — 컨테이너 user(uid 1234)가 쓸 수 있어야 함
./bootstrap.sh          # 또는 README의 수동 생성 절차 참고

# 2) 설정 복사 후 필요 시 수정
cp .env.example .env    # GPU_DEVICE_ID, WEBRTC_PORT 등 확인

# 3) 기동
docker compose up -d

# 4) 로그 확인 (초기 부팅/셰이더 컴파일에 수 분 소요)
docker compose logs -f
```

접속: **Isaac Sim WebRTC Streaming Client**(NVIDIA 제공 별도 클라이언트 앱)를 실행해 서버 주소에 호스트 IP를 입력하고 포트 **49100**으로 연결한다.
- 같은 PC면 `127.0.0.1`, LAN이면 호스트 LAN IP(예: `192.168.1.78`), Tailscale이면 호스트 Tailscale IP(예: `100.81.108.32`)를 입력한다.
- 포트는 `0.0.0.0:49100`(tcp+udp)로 게시되어 모든 인터페이스에서 접근 가능하다.

## 파일 구조

```
.
├── CLAUDE.md                     # 이 문서
├── README.md                     # 운영 명령 요약(한국어)
├── docker-compose.yml            # 메인 서비스 정의
├── docker-compose.autoheal.yml   # (선택) unhealthy 시 자동 재시작 오버레이
├── .env.example                  # 설정 템플릿(커밋됨)
├── .env                          # 실제 설정(커밋 제외)
├── bootstrap.sh                  # isaac-data/workspace 디렉터리 생성
├── isaac-data/                   # 영속 데이터(캐시/로그/data/documents) — 커밋 제외
└── workspace/                    # 사용자 작업물(USD/스크립트) — /workspace 로 마운트
```

## 동작 방식

### GPU 고정 (사용량 제한)
`docker-compose.yml`의 `deploy.resources.reservations.devices.device_ids`로 **단일 GPU 인덱스**만 컨테이너에 노출한다. 기본값은 `GPU_DEVICE_ID=1` (GPU0은 호스트 디스플레이 연결, GPU1은 헤드리스 렌더링에 적합). RTX 3090은 MIG를 지원하지 않으므로 compute 하드 분할 대신 **디바이스 격리** 방식으로 사용량을 제한한다.

### 네트워크 / 포트 포워딩
bridge 네트워킹을 쓰고 `ports:`로 WebRTC 포트를 **`0.0.0.0:49100`(tcp+udp)** 에 게시한다. 모든 호스트 인터페이스(localhost, LAN, Tailscale 등)에서 접속 가능하다. Docker가 iptables 를 직접 다루므로 **ufw 가 active여도 게시 포트는 우회되어 외부에서 접근**된다(별도 ufw 규칙 불필요). 포트는 `.env`의 `WEBRTC_PORT`로 바꿀 수 있다. (Isaac Sim 5.1.0의 WebRTC 신호+미디어는 49100 한 포트로 멀티플렉싱되며, `PUBLIC_IP` 환경변수는 5.1.0이 읽지 않아 사용하지 않는다.)

### 자동 재시작
`restart: unless-stopped` — 비정상 종료(크래시·non-zero exit) 시 즉시 재기동한다. 사용자가 `docker compose stop`으로 명시적으로 멈추면 재시작하지 않는다.
프로세스가 살아있지만 "행(hang)"인 경우는 `healthcheck`(컨테이너 내부에서 `curl`로 WebRTC 신호 포트 49100 응답 확인)로 unhealthy 판정하고, 선택적 `docker-compose.autoheal.yml`을 함께 올리면 unhealthy 컨테이너를 자동 재시작한다.

### 볼륨(영속성)
컨테이너 HOME은 `/isaac-sim`(user `isaac-sim`, uid 1234). NVIDIA 공식 경로를 호스트 `isaac-data/`에 bind mount 한다:

| 호스트 | 컨테이너 | 용도 |
|---|---|---|
| `isaac-data/cache/kit` | `/isaac-sim/kit/cache` | Kit 캐시 |
| `isaac-data/cache/ov` | `/isaac-sim/.cache/ov` | Omniverse 캐시 |
| `isaac-data/cache/pip` | `/isaac-sim/.cache/pip` | pip 캐시 |
| `isaac-data/cache/glcache` | `/isaac-sim/.cache/nvidia/GLCache` | GL 셰이더 캐시 |
| `isaac-data/cache/computecache` | `/isaac-sim/.nv/ComputeCache` | CUDA 캐시 |
| `isaac-data/logs` | `/isaac-sim/.nvidia-omniverse/logs` | 로그 |
| `isaac-data/data` | `/isaac-sim/.local/share/ov/data` | OV 데이터 |
| `isaac-data/documents` | `/isaac-sim/Documents` | 문서/저장물 |
| `workspace` | `/workspace` | 사용자 작업물 |

> 권한 주의: 컨테이너가 uid 1234로 실행되므로 `isaac-data/` 하위는 uid 1234가 쓸 수 있어야 한다. `bootstrap.sh`가 디렉터리 생성 후 권한을 맞춘다.

## .env 설정 항목

| 변수 | 기본값 | 설명 |
|---|---|---|
| `ISAAC_SIM_VERSION` | `5.1.0` | Isaac Sim 이미지 태그 |
| `CONTAINER_NAME` | `isaac-sim-webrtc` | 컨테이너 이름 |
| `GPU_DEVICE_ID` | `1` | 고정할 GPU 인덱스 |
| `DATA_ROOT` | `./isaac-data` | 영속 데이터 루트 |
| `WEBRTC_PORT` | `49100` | 게시할 WebRTC 신호+미디어 포트 (0.0.0.0 바인딩) |

## 자주 쓰는 명령어

```bash
docker compose up -d                 # 백그라운드 기동
docker compose logs -f               # 로그 추적
docker compose ps                    # 상태/healthcheck 확인
docker compose restart               # 수동 재시작
docker compose down                  # 중지+제거(데이터는 isaac-data/에 유지)
docker compose stop                  # 중지(자동 재시작 안 됨)

# autoheal 포함 기동(행 상태도 자동 복구)
docker compose -f docker-compose.yml -f docker-compose.autoheal.yml up -d

# GPU 사용 확인 (GPU1에만 프로세스가 보여야 함)
nvidia-smi

# 캐시 초기화(셰이더 등 재컴파일 유발)
rm -rf isaac-data/cache/*
```

## 트러블슈팅

- **WebRTC 화면이 안 뜸 / 원격 접속 불가**: 접속은 브라우저가 아니라 Isaac Sim WebRTC Streaming Client 앱으로 `호스트IP:49100`에 연결한다(Tailscale이면 호스트 Tailscale IP). 포트는 `0.0.0.0:49100`(tcp+udp)로 게시되며 Docker가 ufw를 우회하므로 일반적으로 추가 방화벽 설정은 불필요하다. 신호(HTTP 501 응답)는 되는데 영상만 안 나오면, 일부 환경에서 미디어가 추가 UDP 포트(예: 47998)를 쓸 수 있으니 `docker-compose.yml`의 `ports:`에 `47998:47998/udp`를 추가해 본다.
- **GPU 인식 실패**: `docker info | grep -i runtime`에 `nvidia`가 있는지, `nvidia-ctk` 설치 여부 확인.
- **권한 에러(캐시 쓰기 실패)**: `isaac-data/` 하위가 uid 1234가 쓸 수 있는지 확인(`bootstrap.sh` 재실행 또는 `chmod -R 777 isaac-data`).
- **부팅이 느림**: 최초 기동은 셰이더 캐시 컴파일로 수 분 소요. `healthcheck`의 `start_period`가 180s로 설정됨. 두 번째 기동부터는 캐시 재사용으로 빨라짐.
- **두 GPU를 모두 쓰고 싶음**: `.env`에서 `GPU_DEVICE_ID`를 바꾸거나 compose의 `device_ids`를 `['0','1']`로 수정.
