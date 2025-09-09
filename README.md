# BK Admin Portal

A modern, full-stack React application with Express.js API designed for AWS Lambda deployment.

## 🚀 Quick Start

### Prerequisites
- Node.js 20.x
- AWS CLI configured
- Git repository cloned

### Installation
```bash
npm install
```

### Development
```bash
npm run dev
```

Your application will be available at `http://localhost:5173`.

## 📚 Documentation

All project documentation is organized in the `docs/` directory:

- **[Deployment Guide](docs/DEPLOYMENT_QUICK_REFERENCE.md)** - Quick deployment reference and troubleshooting
- **[API Documentation](docs/API_README.md)** - Express.js API endpoints and usage
- **[AWS Roles and Credentials](docs/AWS_ROLES_AND_CREDENTIALS.md)** - AWS authentication and role management

## 🏗️ Project Structure

```
bk-admin-portal/
├── app/                    # React Router frontend
├── api/                    # Express.js API
├── docs/                   # Project documentation
├── scripts/                # Deployment and utility scripts
├── cloudformation/         # AWS infrastructure templates
└── server/                 # Server-side rendering setup
```

## 🚀 Deployment

### Quick Deploy
```bash
# Development
./scripts/deploy.sh

# Production
./scripts/deploy.sh -e prod
```

### Individual Components
```bash
# Infrastructure only
./scripts/deploy.sh --infrastructure-only

# Frontend only
./scripts/deploy.sh --frontend-only

# API only
./scripts/deploy.sh --api-only
```

For detailed deployment instructions, see [Deployment Guide](docs/DEPLOYMENT_QUICK_REFERENCE.md).

## 🔧 Environment Configuration

This project uses a **CloudFormation-only deployment strategy**. All deployment configuration comes from CloudFormation stack outputs. Local `.env` files are only used for development. See [AWS Roles and Credentials Guide](docs/AWS_ROLES_AND_CREDENTIALS.md) for detailed configuration.

## 🛠️ Development

### Frontend (React Router)
- Server-side rendering
- Hot Module Replacement (HMR)
- TypeScript support
- TailwindCSS styling

### Backend (Express.js API)
- AWS Lambda compatible
- TypeScript support
- RESTful API endpoints
- Security middleware

## 📞 Support

- Check [Deployment Guide](docs/DEPLOYMENT_QUICK_REFERENCE.md) for troubleshooting
- Review [AWS Roles and Credentials Guide](docs/AWS_ROLES_AND_CREDENTIALS.md) for configuration
- Consult [API Documentation](docs/API_README.md) for endpoint details
- Create GitHub issue for bugs or questions

---
