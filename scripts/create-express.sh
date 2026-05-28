#!/usr/bin/env bash
set -euo pipefail

# ============================================================
# create-express.sh — Production-grade Express.js scaffolding
# ============================================================

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

print_banner() {
  echo ""
  echo -e "${CYAN}${BOLD}"
  echo "  ╔══════════════════════════════════════════════╗"
  echo "  ║   create-express — Express.js Scaffolder     ║"
  echo "  ╚══════════════════════════════════════════════╝"
  echo -e "${NC}"
}

log_step()    { echo -e "\n${BLUE}${BOLD}→ $1${NC}"; }
log_success() { echo -e "  ${GREEN}✓ $1${NC}"; }
log_warning() { echo -e "  ${YELLOW}⚠ $1${NC}"; }
log_error()   { echo -e "  ${RED}✗ $1${NC}" >&2; }
log_info()    { echo -e "  ${DIM}$1${NC}"; }
die()         { log_error "$1"; exit 1; }
cmd_exists()  { command -v "$1" &>/dev/null; }

# ============================================================
# Dependency checks
# ============================================================

check_required_deps() {
  log_step "Checking system dependencies"
  cmd_exists node || die "Node.js is required. Install from https://nodejs.org"
  cmd_exists git  || die "Git is required."
  local nv
  nv=$(node -v | sed 's/v//' | cut -d. -f1)
  [[ "$nv" -ge 18 ]] || die "Node.js 18+ required (found $(node -v))"
  log_success "Node.js $(node -v)"
  log_success "Git $(git --version | awk '{print $3}')"
}

check_gum() {
  if cmd_exists gum; then
    USE_GUM=true
    log_success "gum found — using rich TUI"
  else
    USE_GUM=false
    log_warning "gum not found — falling back to basic prompts"
    log_info "Install gum for a better experience: https://github.com/charmbracelet/gum"
  fi
}

detect_pkg_managers() {
  AVAILABLE_PKG_MANAGERS=()
  cmd_exists npm  && AVAILABLE_PKG_MANAGERS+=("npm")
  cmd_exists pnpm && AVAILABLE_PKG_MANAGERS+=("pnpm")
  cmd_exists yarn && AVAILABLE_PKG_MANAGERS+=("yarn")
  cmd_exists bun  && AVAILABLE_PKG_MANAGERS+=("bun")
  [[ ${#AVAILABLE_PKG_MANAGERS[@]} -eq 0 ]] && die "No package manager found."
  true
}

# ============================================================
# TUI wrappers
# ============================================================

tui_choose() {
  local header="$1"; shift
  if [[ "$USE_GUM" == true ]]; then
    gum choose --header "$header" "$@"
  else
    echo -e "\n${BOLD}$header${NC}"
    local i=1
    for opt in "$@"; do echo "  $i) $opt"; ((i++)); done
    local sel
    read -rp "Choice [1]: " sel
    sel="${sel:-1}"
    local arr=("$@")
    echo "${arr[$((sel-1))]}"
  fi
}

tui_multiselect() {
  local header="$1"; shift
  if [[ "$USE_GUM" == true ]]; then
    local result
    result=$(gum choose --no-limit --header "$header" "$@" </dev/tty 2>/dev/tty || true)
    echo "$result"
  else
    echo -e "\n${BOLD}$header${NC}"
    local i=1
    for opt in "$@"; do echo "  $i) $opt"; ((i++)); done
    echo -e "  ${DIM}Enter space-separated numbers (e.g. 1 3 5), or press Enter to skip${NC}"
    local sels
    read -rp "Selections: " sels
    local arr=("$@")
    local result=""
    for n in $sels; do
      local idx=$((n-1))
      [[ -n "${arr[$idx]:-}" ]] && result+="${arr[$idx]}"$'\n'
    done
    echo -n "$result"
  fi
}

tui_input() {
  local placeholder="$1"
  local default="${2:-}"
  if [[ "$USE_GUM" == true ]]; then
    local val
    val=$(gum input --placeholder "$placeholder" --value "$default" 2>/dev/null || true)
    echo "${val:-$default}"
  else
    local val
    read -rp "$(echo -e "${BOLD}$placeholder${NC} [${default}]: ")" val
    echo "${val:-$default}"
  fi
}

tui_confirm() {
  local msg="$1"
  if [[ "$USE_GUM" == true ]]; then
    gum confirm "$msg" 2>/dev/null
  else
    local ans
    read -rp "$(echo -e "${BOLD}$msg${NC} [Y/n]: ")" ans
    [[ "${ans:-Y}" =~ ^[Yy]$ ]]
  fi
}

tui_spin() {
  local title="$1"; shift
  if [[ "$USE_GUM" == true ]]; then
    gum spin --spinner dot --title "$title" -- "$@" 2>/dev/null || "$@"
  else
    echo -e "  ${DIM}${title}...${NC}"
    "$@" &>/dev/null
  fi
}

# ============================================================
# Collect project configuration
# ============================================================

collect_config() {
  echo -e "\n${MAGENTA}${BOLD}  Project Configuration${NC}\n"

  # Project name
  if [[ -n "${1:-}" ]]; then
    PROJECT_NAME="$1"
  else
    PROJECT_NAME=$(tui_input "Project name" "my-express-app")
    PROJECT_NAME="${PROJECT_NAME:-my-express-app}"
  fi
  [[ "$PROJECT_NAME" =~ ^[a-zA-Z0-9._-]+$ ]] || die "Invalid project name."
  [[ -d "$PROJECT_NAME" ]] && die "Directory '$PROJECT_NAME' already exists."

  # Package manager
  PKG_MANAGER=$(tui_choose "Package manager:" "${AVAILABLE_PKG_MANAGERS[@]}")

  # Language
  LANG_CHOICE=$(tui_choose "Language:" "TypeScript" "JavaScript")
  USE_TS=false; [[ "$LANG_CHOICE" == "TypeScript" ]] && USE_TS=true

  # Database
  DATABASE=$(tui_choose "Database:" "PostgreSQL" "MongoDB" "MySQL" "SQLite" "None")

  # ORM / ODM
  ORM="None"
  case "$DATABASE" in
    PostgreSQL|MySQL|SQLite)
      ORM=$(tui_choose "ORM:" "Prisma" "Drizzle ORM" "TypeORM" "Sequelize" "None") ;;
    MongoDB)
      ORM=$(tui_choose "ODM:" "Mongoose" "Prisma Mongo" "Native Driver") ;;
  esac

  # Features
  log_step "Select additional features"
  FEATURES=$(tui_multiselect "Features (toggle/select):" \
    "JWT Auth" \
    "RBAC" \
    "Redis" \
    "Docker" \
    "Swagger" \
    "Rate Limiting" \
    "Helmet" \
    "CORS" \
    "Winston Logging" \
    "Pino Logging" \
    "Zod" \
    "Joi" \
    "Valibot" \
    "Vitest" \
    "Jest" \
    "ESLint" \
    "Prettier" \
    "Husky" \
    "GitHub Actions" \
    "Multer" \
    "Socket.IO" \
    "Bull Queue" \
    "Nodemailer" \
    "Env Validation")

  has() { echo "$FEATURES" | grep -qF "$1"; }

  USE_JWT=false;       has "JWT Auth"         && USE_JWT=true
  USE_RBAC=false;      has "RBAC"             && USE_RBAC=true
  USE_REDIS=false;     has "Redis"            && USE_REDIS=true
  USE_DOCKER=false;    has "Docker"           && USE_DOCKER=true
  USE_SWAGGER=false;   has "Swagger"          && USE_SWAGGER=true
  USE_RATELIMIT=false; has "Rate Limiting"    && USE_RATELIMIT=true
  USE_HELMET=false;    has "Helmet"           && USE_HELMET=true
  USE_CORS=false;      has "CORS"             && USE_CORS=true
  USE_WINSTON=false;   has "Winston Logging"  && USE_WINSTON=true
  USE_PINO=false;      has "Pino Logging"     && USE_PINO=true
  USE_ZOD=false;       has "Zod"              && USE_ZOD=true
  USE_JOI=false;       has "Joi"              && USE_JOI=true
  USE_VALIBOT=false;   has "Valibot"          && USE_VALIBOT=true
  USE_VITEST=false;    has "Vitest"           && USE_VITEST=true
  USE_JEST=false;      has "Jest"             && USE_JEST=true
  USE_ESLINT=false;    has "ESLint"           && USE_ESLINT=true
  USE_PRETTIER=false;  has "Prettier"         && USE_PRETTIER=true
  USE_HUSKY=false;     has "Husky"            && USE_HUSKY=true
  USE_GHA=false;       has "GitHub Actions"   && USE_GHA=true
  USE_MULTER=false;    has "Multer"           && USE_MULTER=true
  USE_SOCKET=false;    has "Socket.IO"        && USE_SOCKET=true
  USE_BULL=false;      has "Bull Queue"       && USE_BULL=true
  USE_EMAIL=false;     has "Nodemailer"       && USE_EMAIL=true
  USE_ENVVAL=false;    has "Env Validation"   && USE_ENVVAL=true

  USE_MODULAR=false
  tui_confirm "Use modular architecture? (src/modules/feature/)" && USE_MODULAR=true

  # Summary
  echo ""
  echo -e "${CYAN}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${BOLD}  Project Summary${NC}"
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  printf "  %-12s %s\n" "Name:"       "$PROJECT_NAME"
  printf "  %-12s %s\n" "Manager:"    "$PKG_MANAGER"
  printf "  %-12s %s\n" "Language:"   "$LANG_CHOICE"
  printf "  %-12s %s\n" "Database:"   "$DATABASE"
  printf "  %-12s %s\n" "ORM/ODM:"    "$ORM"
  printf "  %-12s %s\n" "Modular:"    "$([[ "$USE_MODULAR" == true ]] && echo Yes || echo No)"
  echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo ""
  tui_confirm "Create project?" || die "Aborted."
}

# ============================================================
# Helper: file extension
# ============================================================
ext() { [[ "$USE_TS" == true ]] && echo "ts" || echo "js"; }

# ============================================================
# Create directory scaffold
# ============================================================

create_structure() {
  log_step "Creating project structure"
  mkdir -p "$PROJECT_NAME"
  cd "$PROJECT_NAME"

  local dirs=(
    src/config src/controllers src/services src/repositories
    src/routes src/middlewares src/validators src/schemas
    src/utils src/lib src/db src/types src/interfaces
    src/constants src/tests
  )
  [[ "$USE_MODULAR" == true ]] && dirs+=(src/modules/user src/modules/auth)
  [[ "$USE_SOCKET"  == true ]] && dirs+=(src/sockets)
  [[ "$USE_BULL"    == true ]] && dirs+=(src/jobs)
  [[ "$USE_SWAGGER" == true ]] && dirs+=(src/docs)
  [[ "$USE_MULTER"  == true ]] && dirs+=(src/uploads)
  [[ "$USE_GHA"     == true ]] && dirs+=(.github/workflows)

  for d in "${dirs[@]}"; do mkdir -p "$d"; done
  log_success "Directories created"
}

# ============================================================
# package.json
# ============================================================

gen_package_json() {
  local main_file dev_cmd
  [[ "$USE_TS" == true ]] && main_file="dist/server.js" || main_file="src/server.js"
  [[ "$USE_TS" == true ]] && dev_cmd="tsx watch src/server.ts" || dev_cmd="node --watch src/server.js"

  # Build scripts object in bash, then write JSON via python3
  local py_scripts="scripts = {}"$'\n'
  py_scripts+="scripts['dev']   = '${dev_cmd}'"$'\n'
  py_scripts+="scripts['start'] = 'node ${main_file}'"$'\n'
  [[ "$USE_TS"      == true ]] && py_scripts+="scripts['build']       = 'tsc'"$'\n'
  [[ "$USE_ESLINT"  == true ]] && py_scripts+="scripts['lint']        = 'eslint src'"$'\n'
  [[ "$USE_PRETTIER" == true ]] && py_scripts+="scripts['format']      = 'prettier --write src'"$'\n'
  [[ "$USE_VITEST"  == true ]] && py_scripts+="scripts['test']        = 'vitest'"$'\n'
  [[ "$USE_JEST"    == true ]] && py_scripts+="scripts['test']        = 'jest'"$'\n'
  if [[ "$ORM" == "Prisma" || "$ORM" == "Prisma Mongo" ]]; then
    py_scripts+="scripts['db:generate'] = 'prisma generate'"$'\n'
    py_scripts+="scripts['db:migrate']  = 'prisma migrate dev'"$'\n'
    py_scripts+="scripts['db:push']     = 'prisma db push'"$'\n'
    py_scripts+="scripts['db:studio']   = 'prisma studio'"$'\n'
  fi
  if [[ "$ORM" == "Drizzle ORM" ]]; then
    py_scripts+="scripts['db:generate'] = 'drizzle-kit generate'"$'\n'
    py_scripts+="scripts['db:migrate']  = 'drizzle-kit migrate'"$'\n'
    py_scripts+="scripts['db:push']     = 'drizzle-kit push'"$'\n'
  fi

  python3 - <<PYEOF > package.json
import json
${py_scripts}
pkg = {
  'name': '${PROJECT_NAME}',
  'version': '1.0.0',
  'description': 'Production-ready Express.js application',
  'main': '${main_file}',
  'scripts': scripts,
  'keywords': [],
  'author': '',
  'license': 'MIT',
}
print(json.dumps(pkg, indent=2))
PYEOF

  log_success "package.json"
}

# ============================================================
# tsconfig.json
# ============================================================

gen_tsconfig() {
  [[ "$USE_TS" != true ]] && return
  cat > tsconfig.json <<'EOF'
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "commonjs",
    "lib": ["ES2022"],
    "outDir": "./dist",
    "rootDir": "./src",
    "strict": true,
    "esModuleInterop": true,
    "skipLibCheck": true,
    "forceConsistentCasingInFileNames": true,
    "resolveJsonModule": true,
    "declaration": true,
    "sourceMap": true,
    "removeComments": true,
    "baseUrl": ".",
    "paths": {
      "@/*":              ["src/*"],
      "@config/*":        ["src/config/*"],
      "@controllers/*":   ["src/controllers/*"],
      "@services/*":      ["src/services/*"],
      "@routes/*":        ["src/routes/*"],
      "@middlewares/*":   ["src/middlewares/*"],
      "@utils/*":         ["src/utils/*"],
      "@lib/*":           ["src/lib/*"],
      "@db/*":            ["src/db/*"],
      "@types/*":         ["src/types/*"]
    }
  },
  "include": ["src/**/*"],
  "exclude": ["node_modules", "dist", "**/*.test.ts", "**/*.spec.ts"]
}
EOF
  log_success "tsconfig.json"
}

# ============================================================
# src/app.ts / src/app.js
# ============================================================

gen_app() {
  local e; e=$(ext)
  local f="src/app.$e"

  if [[ "$USE_TS" == true ]]; then
    {
      echo "import express, { Application } from 'express';"
      [[ "$USE_CORS"      == true ]] && echo "import cors from 'cors';"
      [[ "$USE_HELMET"    == true ]] && echo "import helmet from 'helmet';"
      echo "import morgan from 'morgan';"
      [[ "$USE_RATELIMIT" == true ]] && echo "import { rateLimiter } from './middlewares/rateLimiter';"
      [[ "$USE_SWAGGER"   == true ]] && echo "import { setupSwagger } from './docs/swagger';"
      echo "import { errorHandler } from './middlewares/errorHandler';"
      echo "import { notFound } from './middlewares/notFound';"
      echo "import router from './routes';"
      echo ""
      echo "const app: Application = express();"
      echo ""
      [[ "$USE_HELMET"    == true ]] && echo "app.use(helmet());"
      [[ "$USE_CORS"      == true ]] && echo "app.use(cors({ origin: process.env.CORS_ORIGIN || '*', credentials: true }));"
      echo "app.use(express.json({ limit: '10mb' }));"
      echo "app.use(express.urlencoded({ extended: true }));"
      echo "app.use(morgan('dev'));"
      [[ "$USE_RATELIMIT" == true ]] && echo "app.use(rateLimiter);"
      echo ""
      [[ "$USE_SWAGGER"   == true ]] && echo "setupSwagger(app);"
      echo "app.use('/api', router);"
      echo ""
      echo "app.use(notFound);"
      echo "app.use(errorHandler);"
      echo ""
      echo "export default app;"
    } > "$f"
  else
    {
      echo "const express = require('express');"
      [[ "$USE_CORS"      == true ]] && echo "const cors = require('cors');"
      [[ "$USE_HELMET"    == true ]] && echo "const helmet = require('helmet');"
      echo "const morgan = require('morgan');"
      [[ "$USE_RATELIMIT" == true ]] && echo "const { rateLimiter } = require('./middlewares/rateLimiter');"
      [[ "$USE_SWAGGER"   == true ]] && echo "const { setupSwagger } = require('./docs/swagger');"
      echo "const { errorHandler } = require('./middlewares/errorHandler');"
      echo "const { notFound } = require('./middlewares/notFound');"
      echo "const router = require('./routes');"
      echo ""
      echo "const app = express();"
      echo ""
      [[ "$USE_HELMET"    == true ]] && echo "app.use(helmet());"
      [[ "$USE_CORS"      == true ]] && echo "app.use(cors({ origin: process.env.CORS_ORIGIN || '*', credentials: true }));"
      echo "app.use(express.json({ limit: '10mb' }));"
      echo "app.use(express.urlencoded({ extended: true }));"
      echo "app.use(morgan('dev'));"
      [[ "$USE_RATELIMIT" == true ]] && echo "app.use(rateLimiter);"
      echo ""
      [[ "$USE_SWAGGER"   == true ]] && echo "setupSwagger(app);"
      echo "app.use('/api', router);"
      echo ""
      echo "app.use(notFound);"
      echo "app.use(errorHandler);"
      echo ""
      echo "module.exports = app;"
    } > "$f"
  fi
  log_success "app.$(ext)"
}

# ============================================================
# src/server.ts / src/server.js
# ============================================================

gen_server() {
  local e; e=$(ext)

  local db_import="" db_connect=""
  if [[ "$ORM" == "Prisma" || "$ORM" == "Prisma Mongo" ]]; then
    [[ "$USE_TS" == true ]] && db_import="import { prisma } from './db';" || db_import="const { prisma } = require('./db');"
    db_connect="    await prisma.\$connect();"
  elif [[ "$ORM" == "Mongoose" || "$ORM" == "Native Driver" ]]; then
    [[ "$USE_TS" == true ]] && db_import="import { connectDB } from './db/connection';" || db_import="const { connectDB } = require('./db/connection');"
    db_connect="    await connectDB();"
  fi

  local redis_import="" redis_connect=""
  if [[ "$USE_REDIS" == true ]]; then
    [[ "$USE_TS" == true ]] && redis_import="import { redisClient } from './lib/redis';" || redis_import="const { redisClient } = require('./lib/redis');"
    redis_connect="    await redisClient.connect();"
  fi

  if [[ "$USE_TS" == true ]]; then
    cat > "src/server.ts" <<EOF
import 'dotenv/config';
import app from './app';
${db_import}
${redis_import}

const PORT = process.env.PORT || 3000;

const start = async (): Promise<void> => {
  try {
${db_connect}
${redis_connect}
    const server = app.listen(PORT, () => {
      console.log(\`🚀 Server running on http://localhost:\${PORT} [\${process.env.NODE_ENV || 'development'}]\`);
    });

    const shutdown = (signal: string) => {
      console.log(\`\${signal} — shutting down\`);
      server.close(() => process.exit(0));
    };
    process.on('SIGTERM', () => shutdown('SIGTERM'));
    process.on('SIGINT',  () => shutdown('SIGINT'));
  } catch (err) {
    console.error('Startup error:', err);
    process.exit(1);
  }
};

start();
EOF
  else
    cat > "src/server.js" <<EOF
require('dotenv/config');
const app = require('./app');
${db_import}
${redis_import}

const PORT = process.env.PORT || 3000;

const start = async () => {
  try {
${db_connect}
${redis_connect}
    const server = app.listen(PORT, () => {
      console.log(\`🚀 Server running on http://localhost:\${PORT} [\${process.env.NODE_ENV || 'development'}]\`);
    });

    const shutdown = (signal) => {
      console.log(\`\${signal} — shutting down\`);
      server.close(() => process.exit(0));
    };
    process.on('SIGTERM', () => shutdown('SIGTERM'));
    process.on('SIGINT',  () => shutdown('SIGINT'));
  } catch (err) {
    console.error('Startup error:', err);
    process.exit(1);
  }
};

start();
EOF
  fi
  log_success "server.$(ext)"
}

# ============================================================
# Routes
# ============================================================

gen_routes() {
  if [[ "$USE_TS" == true ]]; then
    cat > src/routes/index.ts <<'EOF'
import { Router } from 'express';
import healthRouter from './health';

const router = Router();
router.use('/health', healthRouter);

export default router;
EOF
    cat > src/routes/health.ts <<'EOF'
import { Router, Request, Response } from 'express';

const router = Router();

router.get('/', (_req: Request, res: Response) => {
  res.json({ status: 'ok', timestamp: new Date().toISOString(), uptime: process.uptime() });
});

export default router;
EOF
  else
    cat > src/routes/index.js <<'EOF'
const { Router } = require('express');
const healthRouter = require('./health');

const router = Router();
router.use('/health', healthRouter);

module.exports = router;
EOF
    cat > src/routes/health.js <<'EOF'
const { Router } = require('express');
const router = Router();

router.get('/', (_req, res) => {
  res.json({ status: 'ok', timestamp: new Date().toISOString(), uptime: process.uptime() });
});

module.exports = router;
EOF
  fi
  log_success "Routes"
}

# ============================================================
# Middlewares
# ============================================================

gen_middlewares() {
  local e; e=$(ext)

  # errorHandler
  if [[ "$USE_TS" == true ]]; then
    cat > "src/middlewares/errorHandler.ts" <<'EOF'
import { Request, Response, NextFunction } from 'express';
import { ApiError } from '../utils/apiError';

export const errorHandler = (err: Error, _req: Request, res: Response, _next: NextFunction): void => {
  if (err instanceof ApiError) {
    res.status(err.statusCode).json({
      success: false,
      message: err.message,
      errors: err.errors,
      ...(process.env.NODE_ENV === 'development' && { stack: err.stack }),
    });
    return;
  }
  console.error(err);
  res.status(500).json({
    success: false,
    message: 'Internal Server Error',
    ...(process.env.NODE_ENV === 'development' && { stack: err.stack }),
  });
};
EOF
    cat > "src/middlewares/notFound.ts" <<'EOF'
import { Request, Response } from 'express';

export const notFound = (req: Request, res: Response): void => {
  res.status(404).json({ success: false, message: `Route ${req.originalUrl} not found` });
};
EOF
  else
    cat > "src/middlewares/errorHandler.js" <<'EOF'
const { ApiError } = require('../utils/apiError');

const errorHandler = (err, _req, res, _next) => {
  if (err instanceof ApiError) {
    return res.status(err.statusCode).json({
      success: false,
      message: err.message,
      errors: err.errors,
      ...(process.env.NODE_ENV === 'development' && { stack: err.stack }),
    });
  }
  console.error(err);
  res.status(500).json({
    success: false,
    message: 'Internal Server Error',
    ...(process.env.NODE_ENV === 'development' && { stack: err.stack }),
  });
};

module.exports = { errorHandler };
EOF
    cat > "src/middlewares/notFound.js" <<'EOF'
const notFound = (req, res) => {
  res.status(404).json({ success: false, message: `Route ${req.originalUrl} not found` });
};

module.exports = { notFound };
EOF
  fi

  # rateLimiter
  if [[ "$USE_RATELIMIT" == true ]]; then
    if [[ "$USE_TS" == true ]]; then
      cat > "src/middlewares/rateLimiter.ts" <<'EOF'
import rateLimit from 'express-rate-limit';

export const rateLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 100,
  standardHeaders: true,
  legacyHeaders: false,
  message: { success: false, message: 'Too many requests, please try again later.' },
});
EOF
    else
      cat > "src/middlewares/rateLimiter.js" <<'EOF'
const rateLimit = require('express-rate-limit');

const rateLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 100,
  standardHeaders: true,
  legacyHeaders: false,
  message: { success: false, message: 'Too many requests, please try again later.' },
});

module.exports = { rateLimiter };
EOF
    fi
  fi

  # auth middleware
  if [[ "$USE_JWT" == true ]]; then
    if [[ "$USE_TS" == true ]]; then
      cat > "src/middlewares/auth.ts" <<'EOF'
import { Request, Response, NextFunction } from 'express';
import { verifyToken } from '../utils/jwt';
import { ApiError } from '../utils/apiError';

declare global {
  namespace Express {
    interface Request { user?: { id: string; role?: string } }
  }
}

export const authenticate = (req: Request, _res: Response, next: NextFunction): void => {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) throw new ApiError(401, 'No token provided');
  req.user = verifyToken(header.split(' ')[1]) as { id: string; role?: string };
  next();
};

export const authorize = (...roles: string[]) =>
  (req: Request, _res: Response, next: NextFunction): void => {
    if (!req.user || !roles.includes(req.user.role ?? ''))
      throw new ApiError(403, 'Insufficient permissions');
    next();
  };
EOF
    else
      cat > "src/middlewares/auth.js" <<'EOF'
const { verifyToken } = require('../utils/jwt');
const { ApiError } = require('../utils/apiError');

const authenticate = (req, _res, next) => {
  const header = req.headers.authorization;
  if (!header?.startsWith('Bearer ')) throw new ApiError(401, 'No token provided');
  req.user = verifyToken(header.split(' ')[1]);
  next();
};

const authorize = (...roles) => (req, _res, next) => {
  if (!req.user || !roles.includes(req.user.role)) throw new ApiError(403, 'Insufficient permissions');
  next();
};

module.exports = { authenticate, authorize };
EOF
    fi
  fi

  # upload middleware
  if [[ "$USE_MULTER" == true ]]; then
    if [[ "$USE_TS" == true ]]; then
      cat > "src/middlewares/upload.ts" <<'EOF'
import multer from 'multer';
import path from 'path';
import fs from 'fs';

const uploadDir = 'src/uploads';
if (!fs.existsSync(uploadDir)) fs.mkdirSync(uploadDir, { recursive: true });

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => cb(null, uploadDir),
  filename: (_req, file, cb) => {
    const ext = path.extname(file.originalname);
    cb(null, `${Date.now()}-${Math.round(Math.random() * 1e9)}${ext}`);
  },
});

export const upload = multer({
  storage,
  limits: { fileSize: 10 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    const allowed = /jpeg|jpg|png|gif|pdf|docx?/;
    if (allowed.test(path.extname(file.originalname).toLowerCase())) return cb(null, true);
    cb(new Error('Invalid file type'));
  },
});
EOF
    else
      cat > "src/middlewares/upload.js" <<'EOF'
const multer = require('multer');
const path   = require('path');
const fs     = require('fs');

const uploadDir = 'src/uploads';
if (!fs.existsSync(uploadDir)) fs.mkdirSync(uploadDir, { recursive: true });

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => cb(null, uploadDir),
  filename: (_req, file, cb) => {
    const ext = path.extname(file.originalname);
    cb(null, `${Date.now()}-${Math.round(Math.random() * 1e9)}${ext}`);
  },
});

const upload = multer({
  storage,
  limits: { fileSize: 10 * 1024 * 1024 },
  fileFilter: (_req, file, cb) => {
    const allowed = /jpeg|jpg|png|gif|pdf|docx?/;
    if (allowed.test(path.extname(file.originalname).toLowerCase())) return cb(null, true);
    cb(new Error('Invalid file type'));
  },
});

module.exports = { upload };
EOF
    fi
  fi

  log_success "Middlewares"
}

# ============================================================
# Utilities
# ============================================================

gen_utils() {
  if [[ "$USE_TS" == true ]]; then
    cat > "src/utils/apiError.ts" <<'EOF'
export class ApiError extends Error {
  constructor(
    public statusCode: number,
    message: string,
    public errors: string[] = [],
  ) {
    super(message);
    this.name = 'ApiError';
    Error.captureStackTrace(this, this.constructor);
  }
}
EOF
    cat > "src/utils/apiResponse.ts" <<'EOF'
export class ApiResponse<T = unknown> {
  readonly success: boolean;
  constructor(
    public statusCode: number,
    public message: string,
    public data: T,
  ) {
    this.success = statusCode < 400;
  }
}
EOF
    cat > "src/utils/asyncHandler.ts" <<'EOF'
import { Request, Response, NextFunction } from 'express';

type Fn = (req: Request, res: Response, next: NextFunction) => Promise<void>;

export const asyncHandler = (fn: Fn) =>
  (req: Request, res: Response, next: NextFunction): void => {
    Promise.resolve(fn(req, res, next)).catch(next);
  };
EOF
  else
    cat > "src/utils/apiError.js" <<'EOF'
class ApiError extends Error {
  constructor(statusCode, message, errors = []) {
    super(message);
    this.name = 'ApiError';
    this.statusCode = statusCode;
    this.errors = errors;
    Error.captureStackTrace(this, this.constructor);
  }
}
module.exports = { ApiError };
EOF
    cat > "src/utils/apiResponse.js" <<'EOF'
class ApiResponse {
  constructor(statusCode, message, data) {
    this.success = statusCode < 400;
    this.statusCode = statusCode;
    this.message = message;
    this.data = data;
  }
}
module.exports = { ApiResponse };
EOF
    cat > "src/utils/asyncHandler.js" <<'EOF'
const asyncHandler = (fn) => (req, res, next) => Promise.resolve(fn(req, res, next)).catch(next);
module.exports = { asyncHandler };
EOF
  fi

  # JWT utils
  if [[ "$USE_JWT" == true ]]; then
    if [[ "$USE_TS" == true ]]; then
      cat > "src/utils/jwt.ts" <<'EOF'
import jwt from 'jsonwebtoken';

const SECRET  = process.env.JWT_SECRET  || 'changeme-in-production';
const EXPIRES = process.env.JWT_EXPIRES_IN || '7d';

export const signToken  = (payload: object): string           => jwt.sign(payload, SECRET, { expiresIn: EXPIRES });
export const verifyToken = (token: string): jwt.JwtPayload    => jwt.verify(token, SECRET) as jwt.JwtPayload;
EOF
    else
      cat > "src/utils/jwt.js" <<'EOF'
const jwt = require('jsonwebtoken');
const SECRET  = process.env.JWT_SECRET     || 'changeme-in-production';
const EXPIRES = process.env.JWT_EXPIRES_IN || '7d';

const signToken  = (payload) => jwt.sign(payload, SECRET, { expiresIn: EXPIRES });
const verifyToken = (token)  => jwt.verify(token, SECRET);

module.exports = { signToken, verifyToken };
EOF
    fi
  fi

  log_success "Utilities"
}

# ============================================================
# Config / env
# ============================================================

gen_config() {
  if [[ "$USE_TS" == true ]]; then
    if [[ "$USE_ENVVAL" == true && "$USE_ZOD" == true ]]; then
      cat > "src/config/env.ts" <<'EOF'
import { z } from 'zod';

const schema = z.object({
  NODE_ENV:     z.enum(['development', 'production', 'test']).default('development'),
  PORT:         z.string().default('3000'),
  DATABASE_URL: z.string().optional(),
  JWT_SECRET:   z.string().optional(),
  JWT_EXPIRES_IN: z.string().default('7d'),
  REDIS_URL:    z.string().optional(),
  CORS_ORIGIN:  z.string().default('*'),
});

const parsed = schema.safeParse(process.env);
if (!parsed.success) {
  console.error('❌ Invalid environment variables:\n', parsed.error.format());
  process.exit(1);
}

export const env = parsed.data;
export type Env = typeof env;
EOF
    else
      cat > "src/config/env.ts" <<'EOF'
export const env = {
  NODE_ENV:     process.env.NODE_ENV     || 'development',
  PORT:         process.env.PORT         || '3000',
  DATABASE_URL: process.env.DATABASE_URL || '',
  JWT_SECRET:   process.env.JWT_SECRET   || 'changeme',
  REDIS_URL:    process.env.REDIS_URL    || '',
  CORS_ORIGIN:  process.env.CORS_ORIGIN  || '*',
} as const;
EOF
    fi
  else
    cat > "src/config/env.js" <<'EOF'
const env = {
  NODE_ENV:     process.env.NODE_ENV     || 'development',
  PORT:         process.env.PORT         || '3000',
  DATABASE_URL: process.env.DATABASE_URL || '',
  JWT_SECRET:   process.env.JWT_SECRET   || 'changeme',
  REDIS_URL:    process.env.REDIS_URL    || '',
  CORS_ORIGIN:  process.env.CORS_ORIGIN  || '*',
};
module.exports = { env };
EOF
  fi
  log_success "Config"
}

# ============================================================
# Database / ORM
# ============================================================

gen_db() {
  [[ "$DATABASE" == "None" || "$ORM" == "None" ]] && return

  case "$ORM" in
    Prisma|"Prisma Mongo")
      mkdir -p prisma
      local provider
      case "$DATABASE" in
        PostgreSQL) provider="postgresql" ;;
        MySQL)      provider="mysql" ;;
        SQLite)     provider="sqlite" ;;
        MongoDB)    provider="mongodb" ;;
      esac
      cat > "prisma/schema.prisma" <<EOF
generator client {
  provider = "prisma-client-js"
}

datasource db {
  provider = "$provider"
  url      = env("DATABASE_URL")
}

model User {
  id        String   @id @default(cuid())
  email     String   @unique
  name      String?
  createdAt DateTime @default(now())
  updatedAt DateTime @updatedAt
}
EOF
      if [[ "$USE_TS" == true ]]; then
        cat > "src/db/index.ts" <<'EOF'
import { PrismaClient } from '@prisma/client';

export const prisma = new PrismaClient({
  log: process.env.NODE_ENV === 'development' ? ['query', 'warn', 'error'] : ['error'],
});
EOF
      else
        cat > "src/db/index.js" <<'EOF'
const { PrismaClient } = require('@prisma/client');

const prisma = new PrismaClient({
  log: process.env.NODE_ENV === 'development' ? ['query', 'warn', 'error'] : ['error'],
});
module.exports = { prisma };
EOF
      fi
      ;;

    "Drizzle ORM")
      local driver
      case "$DATABASE" in
        PostgreSQL) driver="pg" ;;
        MySQL)      driver="mysql2" ;;
        SQLite)     driver="better-sqlite3" ;;
      esac
      if [[ "$USE_TS" == true ]]; then
        cat > "drizzle.config.ts" <<EOF
import type { Config } from 'drizzle-kit';
export default {
  schema: './src/db/schema.ts',
  out:    './drizzle',
  driver: '$driver',
  dbCredentials: { connectionString: process.env.DATABASE_URL! },
} satisfies Config;
EOF
        cat > "src/db/schema.ts" <<'EOF'
import { pgTable, serial, varchar, timestamp } from 'drizzle-orm/pg-core';

export const users = pgTable('users', {
  id:        serial('id').primaryKey(),
  email:     varchar('email', { length: 255 }).notNull().unique(),
  name:      varchar('name',  { length: 255 }),
  createdAt: timestamp('created_at').defaultNow(),
});
EOF
        cat > "src/db/index.ts" <<'EOF'
import { drizzle } from 'drizzle-orm/node-postgres';
import { Pool } from 'pg';
import * as schema from './schema';

const pool = new Pool({ connectionString: process.env.DATABASE_URL });
export const db = drizzle(pool, { schema });
EOF
      fi
      ;;

    Mongoose|"Native Driver")
      if [[ "$USE_TS" == true ]]; then
        cat > "src/db/connection.ts" <<'EOF'
import mongoose from 'mongoose';

export const connectDB = async (): Promise<void> => {
  const uri = process.env.DATABASE_URL || process.env.MONGODB_URI || '';
  await mongoose.connect(uri);
  console.log('MongoDB connected');
};
EOF
      else
        cat > "src/db/connection.js" <<'EOF'
const mongoose = require('mongoose');

const connectDB = async () => {
  const uri = process.env.DATABASE_URL || process.env.MONGODB_URI || '';
  await mongoose.connect(uri);
  console.log('MongoDB connected');
};
module.exports = { connectDB };
EOF
      fi
      ;;
  esac

  log_success "Database config"
}

# ============================================================
# Logger
# ============================================================

gen_logger() {
  [[ "$USE_WINSTON" != true && "$USE_PINO" != true ]] && return

  if [[ "$USE_WINSTON" == true ]]; then
    mkdir -p logs
    if [[ "$USE_TS" == true ]]; then
      cat > "src/lib/logger.ts" <<'EOF'
import winston from 'winston';

export const logger = winston.createLogger({
  level: process.env.LOG_LEVEL || 'info',
  format: winston.format.combine(
    winston.format.timestamp(),
    winston.format.errors({ stack: true }),
    process.env.NODE_ENV === 'production' ? winston.format.json() : winston.format.prettyPrint(),
  ),
  transports: [
    new winston.transports.Console(),
    new winston.transports.File({ filename: 'logs/error.log', level: 'error' }),
    new winston.transports.File({ filename: 'logs/combined.log' }),
  ],
});
EOF
    else
      cat > "src/lib/logger.js" <<'EOF'
const winston = require('winston');

const logger = winston.createLogger({
  level: process.env.LOG_LEVEL || 'info',
  format: winston.format.combine(
    winston.format.timestamp(),
    winston.format.errors({ stack: true }),
    process.env.NODE_ENV === 'production' ? winston.format.json() : winston.format.prettyPrint(),
  ),
  transports: [
    new winston.transports.Console(),
    new winston.transports.File({ filename: 'logs/error.log', level: 'error' }),
    new winston.transports.File({ filename: 'logs/combined.log' }),
  ],
});
module.exports = { logger };
EOF
    fi
  fi

  if [[ "$USE_PINO" == true ]]; then
    if [[ "$USE_TS" == true ]]; then
      cat > "src/lib/logger.ts" <<'EOF'
import pino from 'pino';

export const logger = pino({
  level: process.env.LOG_LEVEL || 'info',
  transport: process.env.NODE_ENV !== 'production'
    ? { target: 'pino-pretty', options: { colorize: true } }
    : undefined,
});
EOF
    else
      cat > "src/lib/logger.js" <<'EOF'
const pino = require('pino');

const logger = pino({
  level: process.env.LOG_LEVEL || 'info',
  transport: process.env.NODE_ENV !== 'production'
    ? { target: 'pino-pretty', options: { colorize: true } }
    : undefined,
});
module.exports = { logger };
EOF
    fi
  fi

  log_success "Logger"
}

# ============================================================
# Redis
# ============================================================

gen_redis() {
  [[ "$USE_REDIS" != true ]] && return
  if [[ "$USE_TS" == true ]]; then
    cat > "src/lib/redis.ts" <<'EOF'
import { createClient } from 'redis';

export const redisClient = createClient({ url: process.env.REDIS_URL || 'redis://localhost:6379' });
redisClient.on('error', (err) => console.error('Redis error:', err));
redisClient.on('connect', () => console.log('Redis connected'));
EOF
  else
    cat > "src/lib/redis.js" <<'EOF'
const { createClient } = require('redis');

const redisClient = createClient({ url: process.env.REDIS_URL || 'redis://localhost:6379' });
redisClient.on('error', (err) => console.error('Redis error:', err));
redisClient.on('connect', () => console.log('Redis connected'));
module.exports = { redisClient };
EOF
  fi
  log_success "Redis client"
}

# ============================================================
# Socket.IO
# ============================================================

gen_socket() {
  [[ "$USE_SOCKET" != true ]] && return
  if [[ "$USE_TS" == true ]]; then
    cat > "src/sockets/index.ts" <<'EOF'
import { Server, Socket } from 'socket.io';
import { Server as HttpServer } from 'http';

export const initSocket = (httpServer: HttpServer): Server => {
  const io = new Server(httpServer, {
    cors: { origin: process.env.CORS_ORIGIN || '*', methods: ['GET', 'POST'] },
  });

  io.on('connection', (socket: Socket) => {
    console.log('Socket connected:', socket.id);
    socket.on('disconnect', () => console.log('Socket disconnected:', socket.id));
  });

  return io;
};
EOF
  else
    cat > "src/sockets/index.js" <<'EOF'
const { Server } = require('socket.io');

const initSocket = (httpServer) => {
  const io = new Server(httpServer, {
    cors: { origin: process.env.CORS_ORIGIN || '*', methods: ['GET', 'POST'] },
  });
  io.on('connection', (socket) => {
    console.log('Socket connected:', socket.id);
    socket.on('disconnect', () => console.log('Socket disconnected:', socket.id));
  });
  return io;
};
module.exports = { initSocket };
EOF
  fi
  log_success "Socket.IO"
}

# ============================================================
# Swagger
# ============================================================

gen_swagger() {
  [[ "$USE_SWAGGER" != true ]] && return
  if [[ "$USE_TS" == true ]]; then
    cat > "src/docs/swagger.ts" <<'EOF'
import swaggerJsdoc from 'swagger-jsdoc';
import swaggerUi from 'swagger-ui-express';
import { Application } from 'express';

const options: swaggerJsdoc.Options = {
  definition: {
    openapi: '3.0.0',
    info: { title: 'API Documentation', version: '1.0.0', description: 'Express REST API' },
    servers: [{ url: '/api' }],
    components: {
      securitySchemes: { bearerAuth: { type: 'http', scheme: 'bearer', bearerFormat: 'JWT' } },
    },
  },
  apis: ['./src/routes/**/*.ts', './src/modules/**/*.ts'],
};

export const setupSwagger = (app: Application): void => {
  const spec = swaggerJsdoc(options);
  app.use('/api-docs', swaggerUi.serve, swaggerUi.setup(spec, { explorer: true }));
  console.log('📖 Swagger docs: http://localhost:3000/api-docs');
};
EOF
  else
    cat > "src/docs/swagger.js" <<'EOF'
const swaggerJsdoc = require('swagger-jsdoc');
const swaggerUi   = require('swagger-ui-express');

const options = {
  definition: {
    openapi: '3.0.0',
    info: { title: 'API Documentation', version: '1.0.0' },
    servers: [{ url: '/api' }],
  },
  apis: ['./src/routes/**/*.js', './src/modules/**/*.js'],
};

const setupSwagger = (app) => {
  const spec = swaggerJsdoc(options);
  app.use('/api-docs', swaggerUi.serve, swaggerUi.setup(spec));
  console.log('📖 Swagger docs: http://localhost:3000/api-docs');
};
module.exports = { setupSwagger };
EOF
  fi
  log_success "Swagger"
}

# ============================================================
# Bull queue
# ============================================================

gen_jobs() {
  [[ "$USE_BULL" != true ]] && return
  if [[ "$USE_TS" == true ]]; then
    cat > "src/jobs/index.ts" <<'EOF'
import Bull from 'bull';

export const emailQueue = new Bull('email', {
  redis: process.env.REDIS_URL || 'redis://localhost:6379',
});

emailQueue.process(async (job) => {
  console.log('Processing job:', job.id, job.data);
});

export const addEmailJob = (data: object, opts?: Bull.JobOptions) =>
  emailQueue.add(data, opts);
EOF
  else
    cat > "src/jobs/index.js" <<'EOF'
const Bull = require('bull');

const emailQueue = new Bull('email', {
  redis: process.env.REDIS_URL || 'redis://localhost:6379',
});

emailQueue.process(async (job) => {
  console.log('Processing job:', job.id, job.data);
});

const addEmailJob = (data, opts) => emailQueue.add(data, opts);
module.exports = { emailQueue, addEmailJob };
EOF
  fi
  log_success "Bull queue"
}

# ============================================================
# Email (Nodemailer)
# ============================================================

gen_email() {
  [[ "$USE_EMAIL" != true ]] && return
  if [[ "$USE_TS" == true ]]; then
    cat > "src/lib/email.ts" <<'EOF'
import nodemailer from 'nodemailer';

const transporter = nodemailer.createTransport({
  host: process.env.SMTP_HOST  || 'smtp.ethereal.email',
  port: Number(process.env.SMTP_PORT || 587),
  secure: false,
  auth: { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS },
});

export const sendEmail = async (to: string, subject: string, html: string): Promise<void> => {
  await transporter.sendMail({ from: process.env.SMTP_FROM || '"App" <noreply@app.com>', to, subject, html });
};
EOF
  else
    cat > "src/lib/email.js" <<'EOF'
const nodemailer = require('nodemailer');

const transporter = nodemailer.createTransport({
  host: process.env.SMTP_HOST  || 'smtp.ethereal.email',
  port: Number(process.env.SMTP_PORT || 587),
  secure: false,
  auth: { user: process.env.SMTP_USER, pass: process.env.SMTP_PASS },
});

const sendEmail = async (to, subject, html) => {
  await transporter.sendMail({ from: process.env.SMTP_FROM || '"App" <noreply@app.com>', to, subject, html });
};
module.exports = { sendEmail };
EOF
  fi
  log_success "Email service"
}

# ============================================================
# Modular architecture (example user module)
# ============================================================

gen_modules() {
  [[ "$USE_MODULAR" != true ]] && return

  if [[ "$USE_TS" == true ]]; then
    cat > "src/modules/user/user.types.ts" <<'EOF'
export interface User {
  id: string;
  email: string;
  name?: string;
  role: 'user' | 'admin';
  createdAt: Date;
}
EOF
    if [[ "$USE_ZOD" == true ]]; then
      cat > "src/modules/user/user.schema.ts" <<'EOF'
import { z } from 'zod';

export const createUserSchema = z.object({
  email:    z.string().email(),
  name:     z.string().min(2).max(100).optional(),
  password: z.string().min(8),
});

export type CreateUserDto = z.infer<typeof createUserSchema>;
EOF
    fi
    cat > "src/modules/user/user.service.ts" <<'EOF'
import { User } from './user.types';

export class UserService {
  async findAll(): Promise<User[]> { return []; }
  async findById(id: string): Promise<Partial<User>> { return { id }; }
}
EOF
    cat > "src/modules/user/user.controller.ts" <<'EOF'
import { Request, Response } from 'express';
import { asyncHandler } from '../../utils/asyncHandler';
import { ApiResponse } from '../../utils/apiResponse';
import { UserService } from './user.service';

const svc = new UserService();

export const getUsers    = asyncHandler(async (_req, res) => res.json(new ApiResponse(200, 'Users fetched', await svc.findAll())));
export const getUserById = asyncHandler(async (req,  res) => res.json(new ApiResponse(200, 'User fetched',  await svc.findById(req.params.id))));
EOF
    cat > "src/modules/user/user.route.ts" <<'EOF'
import { Router } from 'express';
import { getUsers, getUserById } from './user.controller';

const router = Router();
router.get('/',    getUsers);
router.get('/:id', getUserById);

export default router;
EOF
  fi

  log_success "User module"
}

# ============================================================
# ESLint
# ============================================================

gen_eslint() {
  [[ "$USE_ESLINT" != true ]] && return
  if [[ "$USE_TS" == true ]]; then
    cat > "eslint.config.js" <<'EOF'
const tsPlugin = require('@typescript-eslint/eslint-plugin');
const tsParser = require('@typescript-eslint/parser');

module.exports = [
  {
    files: ['src/**/*.ts'],
    languageOptions: { parser: tsParser, parserOptions: { project: './tsconfig.json' } },
    plugins: { '@typescript-eslint': tsPlugin },
    rules: {
      '@typescript-eslint/no-unused-vars': ['warn', { argsIgnorePattern: '^_' }],
      '@typescript-eslint/no-explicit-any': 'warn',
      'no-console': 'off',
    },
  },
];
EOF
  else
    cat > ".eslintrc.json" <<'EOF'
{
  "env": { "node": true, "es2022": true },
  "extends": ["eslint:recommended"],
  "parserOptions": { "ecmaVersion": 2022 },
  "rules": {
    "no-unused-vars": ["warn", { "argsIgnorePattern": "^_" }],
    "no-console": "off"
  }
}
EOF
  fi
  log_success "ESLint"
}

# ============================================================
# Prettier
# ============================================================

gen_prettier() {
  [[ "$USE_PRETTIER" != true ]] && return
  cat > ".prettierrc" <<'EOF'
{
  "semi": true,
  "singleQuote": true,
  "tabWidth": 2,
  "trailingComma": "es5",
  "printWidth": 100,
  "bracketSpacing": true,
  "arrowParens": "always"
}
EOF
  cat > ".prettierignore" <<'EOF'
dist
node_modules
*.md
EOF
  log_success "Prettier"
}

# ============================================================
# Husky + lint-staged
# ============================================================

gen_husky() {
  [[ "$USE_HUSKY" != true ]] && return
  mkdir -p .husky
  cat > ".husky/pre-commit" <<'EOF'
#!/bin/sh
. "$(dirname "$0")/_/husky.sh"
npx lint-staged
EOF
  chmod +x .husky/pre-commit

  # Append lint-staged config to package.json using python3
  python3 - <<'PYEOF'
import json, sys
with open('package.json') as f:
    pkg = json.load(f)
pkg['lint-staged'] = {
    'src/**/*.{ts,js}': ['eslint --fix', 'prettier --write']
}
with open('package.json', 'w') as f:
    json.dump(pkg, f, indent=2)
    f.write('\n')
PYEOF

  log_success "Husky + lint-staged"
}

# ============================================================
# GitHub Actions CI
# ============================================================

gen_gha() {
  [[ "$USE_GHA" != true ]] && return
  mkdir -p .github/workflows

  local test_cmd="echo 'No tests configured'"
  [[ "$USE_VITEST" == true || "$USE_JEST" == true ]] && test_cmd="$PKG_MANAGER run test"

  local lint_step=""
  [[ "$USE_ESLINT" == true ]] && lint_step="      - run: ${PKG_MANAGER} run lint"

  local typecheck_step=""
  [[ "$USE_TS" == true ]] && typecheck_step="      - run: npx tsc --noEmit"

  cat > ".github/workflows/ci.yml" <<EOF
name: CI

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

jobs:
  ci:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Setup Node.js
        uses: actions/setup-node@v4
        with:
          node-version: '20'
          cache: '${PKG_MANAGER}'

      - name: Install dependencies
        run: ${PKG_MANAGER} install

${lint_step}
${typecheck_step}

      - name: Test
        run: ${test_cmd}
EOF

  log_success "GitHub Actions"
}

# ============================================================
# Docker
# ============================================================

gen_docker() {
  [[ "$USE_DOCKER" != true ]] && return

  local copy_src build_step start_cmd
  if [[ "$USE_TS" == true ]]; then
    build_step="RUN npm run build"
    copy_src="COPY --from=builder /app/dist ./dist"
    start_cmd='CMD ["node", "dist/server.js"]'
  else
    build_step=""
    copy_src="COPY src ./src"
    start_cmd='CMD ["node", "src/server.js"]'
  fi

  cat > "Dockerfile" <<EOF
FROM node:20-alpine AS base
WORKDIR /app

FROM base AS deps
COPY package*.json ./
RUN npm ci --only=production

FROM base AS builder
COPY package*.json ./
RUN npm ci
COPY . .
${build_step}

FROM base AS runner
ENV NODE_ENV=production
COPY --from=deps /app/node_modules ./node_modules
${copy_src}
COPY package*.json ./
EXPOSE 3000
${start_cmd}
EOF

  # docker-compose
  local db_svc="" volumes=""
  case "$DATABASE" in
    PostgreSQL)
      db_svc="
  postgres:
    image: postgres:16-alpine
    restart: unless-stopped
    environment:
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: postgres
      POSTGRES_DB: ${PROJECT_NAME}
    ports: ['5432:5432']
    volumes: ['pg_data:/var/lib/postgresql/data']"
      volumes="  pg_data:"
      ;;
    MongoDB)
      db_svc="
  mongo:
    image: mongo:7
    restart: unless-stopped
    ports: ['27017:27017']
    volumes: ['mongo_data:/data/db']"
      volumes="  mongo_data:"
      ;;
    MySQL)
      db_svc="
  mysql:
    image: mysql:8
    restart: unless-stopped
    environment:
      MYSQL_ROOT_PASSWORD: root
      MYSQL_DATABASE: ${PROJECT_NAME}
    ports: ['3306:3306']
    volumes: ['mysql_data:/var/lib/mysql']"
      volumes="  mysql_data:"
      ;;
  esac

  local redis_svc=""
  [[ "$USE_REDIS" == true ]] && redis_svc="
  redis:
    image: redis:7-alpine
    restart: unless-stopped
    ports: ['6379:6379']"

  cat > "docker-compose.yml" <<EOF
version: '3.9'

services:
  app:
    build: .
    ports: ['3000:3000']
    env_file: [.env]
    restart: unless-stopped
${db_svc}
${redis_svc}

$([[ -n "$volumes" ]] && echo "volumes:" && echo "$volumes" || true)
EOF

  cat > ".dockerignore" <<'EOF'
node_modules
dist
.git
.env
*.log
coverage
EOF

  log_success "Docker"
}

# ============================================================
# Testing
# ============================================================

gen_tests() {
  if [[ "$USE_VITEST" == true ]]; then
    if [[ "$USE_TS" == true ]]; then
      cat > "vitest.config.ts" <<'EOF'
import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    globals: true,
    environment: 'node',
    coverage: { reporter: ['text', 'json', 'html'], exclude: ['node_modules/', 'dist/'] },
  },
});
EOF
      cat > "src/tests/health.test.ts" <<'EOF'
import { describe, it, expect } from 'vitest';
import request from 'supertest';
import app from '../app';

describe('GET /api/health', () => {
  it('returns 200 with ok status', async () => {
    const res = await request(app).get('/api/health');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('ok');
  });
});
EOF
    else
      cat > "vitest.config.js" <<'EOF'
import { defineConfig } from 'vitest/config';
export default defineConfig({ test: { globals: true, environment: 'node' } });
EOF
      cat > "src/tests/health.test.js" <<'EOF'
import { describe, it, expect } from 'vitest';
import request from 'supertest';
import app from '../app.js';

describe('GET /api/health', () => {
  it('returns 200 with ok status', async () => {
    const res = await request(app).get('/api/health');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('ok');
  });
});
EOF
    fi
    log_success "Vitest"
  fi

  if [[ "$USE_JEST" == true ]]; then
    local e; e=$(ext)
    cat > "jest.config.js" <<EOF
module.exports = {
  $([[ "$USE_TS" == true ]] && echo "preset: 'ts-jest',")
  testEnvironment: 'node',
  testMatch: ['**/*.test.${e}'],
};
EOF
    log_success "Jest"
  fi
}

# ============================================================
# .env + .env.example
# ============================================================

gen_env_files() {
  local db_url=""
  case "$DATABASE" in
    PostgreSQL) db_url="DATABASE_URL=postgresql://postgres:postgres@localhost:5432/${PROJECT_NAME}" ;;
    MySQL)      db_url="DATABASE_URL=mysql://root:root@localhost:3306/${PROJECT_NAME}" ;;
    SQLite)     db_url="DATABASE_URL=file:./dev.db" ;;
    MongoDB)    db_url="DATABASE_URL=mongodb://localhost:27017/${PROJECT_NAME}" ;;
  esac

  {
    echo "NODE_ENV=development"
    echo "PORT=3000"
    [[ -n "$db_url" ]] && echo "$db_url"
    [[ "$USE_JWT"    == true ]] && echo "JWT_SECRET=your-super-secret-jwt-key-change-in-production" && echo "JWT_EXPIRES_IN=7d"
    [[ "$USE_REDIS"  == true ]] && echo "REDIS_URL=redis://localhost:6379"
    [[ "$USE_CORS"   == true ]] && echo "CORS_ORIGIN=http://localhost:3000"
    [[ "$USE_EMAIL"  == true ]] && echo "SMTP_HOST=smtp.ethereal.email" && echo "SMTP_PORT=587" && echo "SMTP_USER=" && echo "SMTP_PASS=" && echo "SMTP_FROM=\"App\" <noreply@app.com>"
  } > .env

  cp .env .env.example
  log_success ".env + .env.example"
}

# ============================================================
# .gitignore
# ============================================================

gen_gitignore() {
  cat > ".gitignore" <<'EOF'
# Dependencies
node_modules/

# Build
dist/
build/

# Env
.env
.env.local
.env.*.local

# Logs
logs/
*.log
npm-debug.log*
pnpm-debug.log*

# Runtime data
pids/
*.pid

# Testing
coverage/
.nyc_output/

# TypeScript
*.tsbuildinfo

# OS
.DS_Store
Thumbs.db

# IDEs
.idea/
.vscode/settings.json

# SQLite
*.sqlite
*.db

# Uploads
src/uploads/*
!src/uploads/.gitkeep
EOF
  log_success ".gitignore"
}

# ============================================================
# README.md
# ============================================================

gen_readme() {
  local run_cmd
  case "$PKG_MANAGER" in
    npm)  run_cmd="npm run" ;;
    pnpm) run_cmd="pnpm" ;;
    yarn) run_cmd="yarn" ;;
    bun)  run_cmd="bun" ;;
  esac

  cat > "README.md" <<EOF
# ${PROJECT_NAME}

Production-ready Express.js application.

## Tech Stack

| Layer | Choice |
|-------|--------|
| Runtime | Node.js + ${LANG_CHOICE} |
| Framework | Express.js |
| Database | ${DATABASE} |
| ORM/ODM | ${ORM} |
$([[ "$USE_JWT"     == true ]] && echo "| Auth | JWT |")
$([[ "$USE_REDIS"   == true ]] && echo "| Cache | Redis |")
$([[ "$USE_SWAGGER" == true ]] && echo "| Docs | Swagger / OpenAPI |")

## Getting Started

\`\`\`bash
# Install dependencies
${PKG_MANAGER} install

# Configure environment
cp .env.example .env
# Edit .env with your values

# Start dev server
${run_cmd} dev
\`\`\`

## Scripts

| Command | Description |
|---------|-------------|
| \`${run_cmd} dev\` | Start dev server with hot-reload |
| \`${run_cmd} build\` | Compile TypeScript |
| \`${run_cmd} start\` | Run production build |
$([[ "$USE_ESLINT"  == true ]] && echo "| \`${run_cmd} lint\` | Run ESLint |")
$([[ "$USE_PRETTIER" == true ]] && echo "| \`${run_cmd} format\` | Format with Prettier |")
$([[ "$USE_VITEST"  == true || "$USE_JEST" == true ]] && echo "| \`${run_cmd} test\` | Run tests |")

## API Endpoints

\`Base URL: http://localhost:3000/api\`

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | \`/health\` | Health check |
$([[ "$USE_SWAGGER" == true ]] && echo "| GET | \`/api-docs\` | Swagger UI |")

## Project Structure

\`\`\`
src/
├── config/          Environment & configuration
├── controllers/     Route controllers
├── services/        Business logic
├── repositories/    Data access layer
├── routes/          Express routers
├── middlewares/     Custom middleware
├── validators/      Request validation schemas
├── utils/           Utility functions
├── lib/             Third-party integrations
├── db/              Database connection & schema
├── types/           TypeScript type definitions
├── tests/           Test files
├── app.$(ext)           Express app setup
└── server.$(ext)        Entry point
\`\`\`
EOF
  log_success "README.md"
}

# ============================================================
# Build dependency lists
# ============================================================

build_deps() {
  PROD=()
  DEV=()

  # Core always
  PROD+=(express dotenv morgan)
  [[ "$USE_CORS"      == true ]] && PROD+=(cors)
  [[ "$USE_HELMET"    == true ]] && PROD+=(helmet)
  [[ "$USE_RATELIMIT" == true ]] && PROD+=(express-rate-limit)

  # TypeScript
  if [[ "$USE_TS" == true ]]; then
    DEV+=(typescript tsx ts-node @types/node @types/express @types/morgan)
    [[ "$USE_CORS"   == true ]] && DEV+=(@types/cors)
  fi

  # ORM / DB
  case "$ORM" in
    Prisma|"Prisma Mongo")
      PROD+=(@prisma/client); DEV+=(prisma) ;;
    "Drizzle ORM")
      PROD+=(drizzle-orm); DEV+=(drizzle-kit)
      case "$DATABASE" in
        PostgreSQL) PROD+=(pg);              [[ "$USE_TS" == true ]] && DEV+=(@types/pg) ;;
        MySQL)      PROD+=(mysql2) ;;
        SQLite)     PROD+=(better-sqlite3);  [[ "$USE_TS" == true ]] && DEV+=(@types/better-sqlite3) ;;
      esac ;;
    TypeORM)
      PROD+=(typeorm reflect-metadata)
      case "$DATABASE" in
        PostgreSQL) PROD+=(pg) ;;
        MySQL)      PROD+=(mysql2) ;;
        SQLite)     PROD+=(better-sqlite3) ;;
      esac ;;
    Sequelize)
      PROD+=(sequelize)
      case "$DATABASE" in
        PostgreSQL) PROD+=(pg pg-hstore) ;;
        MySQL)      PROD+=(mysql2) ;;
        SQLite)     PROD+=(sqlite3) ;;
      esac ;;
    Mongoose)
      PROD+=(mongoose) ;;
    "Native Driver")
      PROD+=(mongodb); [[ "$USE_TS" == true ]] && DEV+=(@types/mongodb) ;;
  esac

  # Features
  [[ "$USE_JWT"    == true ]] && PROD+=(jsonwebtoken bcryptjs) && [[ "$USE_TS" == true ]] && DEV+=(@types/jsonwebtoken @types/bcryptjs)
  [[ "$USE_REDIS"  == true ]] && PROD+=(redis)
  [[ "$USE_WINSTON" == true ]] && PROD+=(winston)
  [[ "$USE_PINO"   == true ]] && PROD+=(pino pino-pretty)
  [[ "$USE_ZOD"    == true ]] && PROD+=(zod)
  [[ "$USE_JOI"    == true ]] && PROD+=(joi)
  [[ "$USE_VALIBOT" == true ]] && PROD+=(valibot)
  [[ "$USE_SOCKET" == true ]] && PROD+=(socket.io)
  [[ "$USE_BULL"   == true ]] && PROD+=(bull) && [[ "$USE_TS" == true ]] && DEV+=(@types/bull)
  [[ "$USE_EMAIL"  == true ]] && PROD+=(nodemailer) && [[ "$USE_TS" == true ]] && DEV+=(@types/nodemailer)
  [[ "$USE_MULTER" == true ]] && PROD+=(multer) && [[ "$USE_TS" == true ]] && DEV+=(@types/multer)

  if [[ "$USE_SWAGGER" == true ]]; then
    PROD+=(swagger-jsdoc swagger-ui-express)
    [[ "$USE_TS" == true ]] && DEV+=(@types/swagger-jsdoc @types/swagger-ui-express)
  fi

  # Testing
  if [[ "$USE_VITEST" == true ]]; then
    DEV+=(vitest supertest @vitest/coverage-v8)
    [[ "$USE_TS" == true ]] && DEV+=(@types/supertest)
  fi
  if [[ "$USE_JEST" == true ]]; then
    DEV+=(jest supertest)
    [[ "$USE_TS" == true ]] && DEV+=(ts-jest @types/jest @types/supertest)
  fi

  # Tooling
  if [[ "$USE_ESLINT" == true ]]; then
    DEV+=(eslint)
    [[ "$USE_TS" == true ]] && DEV+=(@typescript-eslint/eslint-plugin @typescript-eslint/parser)
  fi
  [[ "$USE_PRETTIER" == true ]] && DEV+=(prettier)
  [[ "$USE_HUSKY"   == true ]] && DEV+=(husky lint-staged)
  true
}

install_deps() {
  log_step "Installing dependencies"
  build_deps

  local prod_str="${PROD[*]}"
  local dev_str="${DEV[*]}"

  log_info "Production packages: $prod_str"
  log_info "Dev packages: $dev_str"

  case "$PKG_MANAGER" in
    npm)
      tui_spin "Installing production packages" npm install $prod_str
      [[ -n "$dev_str" ]] && tui_spin "Installing dev packages" npm install -D $dev_str
      ;;
    pnpm)
      tui_spin "Installing production packages" pnpm add $prod_str
      [[ -n "$dev_str" ]] && tui_spin "Installing dev packages" pnpm add -D $dev_str
      ;;
    yarn)
      tui_spin "Installing production packages" yarn add $prod_str
      [[ -n "$dev_str" ]] && tui_spin "Installing dev packages" yarn add -D $dev_str
      ;;
    bun)
      tui_spin "Installing production packages" bun add $prod_str
      [[ -n "$dev_str" ]] && tui_spin "Installing dev packages" bun add -d $dev_str
      ;;
  esac

  log_success "All dependencies installed"
}

# ============================================================
# Post-install setup
# ============================================================

post_setup() {
  # Prisma generate
  if [[ "$ORM" == "Prisma" || "$ORM" == "Prisma Mongo" ]]; then
    tui_spin "Generating Prisma client" npx prisma generate 2>/dev/null || true
    log_success "Prisma client generated"
  fi

  # Husky init
  if [[ "$USE_HUSKY" == true ]]; then
    tui_spin "Initializing Husky" npx husky install 2>/dev/null || true
    log_success "Husky initialized"
  fi

  # Git init
  if ! git -C . rev-parse --git-dir &>/dev/null 2>&1; then
    tui_spin "Initializing git" git init
    git add .
    git commit -m "chore: initial project setup via create-express" --quiet || true
    log_success "Git repository initialized"
  fi
}

# ============================================================
# Final message
# ============================================================

print_done() {
  local run_cmd
  case "$PKG_MANAGER" in
    npm)  run_cmd="npm run" ;;
    pnpm) run_cmd="pnpm" ;;
    yarn) run_cmd="yarn" ;;
    bun)  run_cmd="bun" ;;
  esac

  echo ""
  echo -e "${GREEN}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo -e "${GREEN}${BOLD}  ✓  ${PROJECT_NAME} is ready!${NC}"
  echo -e "${GREEN}${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
  echo ""
  echo -e "  ${BOLD}Next steps:${NC}"
  echo ""
  echo -e "  ${CYAN}cd ${PROJECT_NAME}${NC}"
  echo -e "  ${CYAN}# Edit .env with your configuration${NC}"
  echo -e "  ${CYAN}${run_cmd} dev${NC}"
  echo ""
  echo -e "  ${DIM}API:        http://localhost:3000/api${NC}"
  echo -e "  ${DIM}Health:     http://localhost:3000/api/health${NC}"
  [[ "$USE_SWAGGER" == true ]] && echo -e "  ${DIM}Swagger UI: http://localhost:3000/api-docs${NC}"
  echo ""
}

# ============================================================
# Main
# ============================================================

main() {
  print_banner
  check_required_deps
  check_gum
  detect_pkg_managers
  collect_config "${1:-}"

  log_step "Generating project files"
  create_structure
  gen_package_json
  gen_tsconfig
  gen_app
  gen_server
  gen_routes
  gen_middlewares
  gen_utils
  gen_config
  gen_db
  gen_logger
  gen_redis
  gen_socket
  gen_swagger
  gen_jobs
  gen_email
  gen_modules
  gen_eslint
  gen_prettier
  gen_husky
  gen_gha
  gen_docker
  gen_tests
  gen_env_files
  gen_gitignore
  gen_readme

  install_deps
  post_setup
  print_done
}

main "$@"
