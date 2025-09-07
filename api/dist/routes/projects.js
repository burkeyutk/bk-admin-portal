import { Router } from 'express';
const router = Router();
// GET /api/projects - Get all projects
router.get('/', (req, res) => {
    res.json({
        projects: [
            {
                id: 1,
                name: 'Consumer Preferences Study',
                description: 'Understanding consumer preferences for new products',
                status: 'active',
                startDate: '2024-01-01',
                endDate: '2024-03-31',
                budget: 50000,
                panelistCount: 25
            },
            {
                id: 2,
                name: 'Brand Awareness Research',
                description: 'Measuring brand awareness across different demographics',
                status: 'planning',
                startDate: '2024-02-15',
                endDate: '2024-05-15',
                budget: 75000,
                panelistCount: 40
            }
        ]
    });
});
// GET /api/projects/:id - Get project by ID
router.get('/:id', (req, res) => {
    const { id } = req.params;
    res.json({
        project: {
            id: parseInt(id),
            name: 'Consumer Preferences Study',
            description: 'Understanding consumer preferences for new products',
            status: 'active',
            startDate: '2024-01-01',
            endDate: '2024-03-31',
            budget: 50000,
            panelistCount: 25,
            surveys: [
                { id: 1, name: 'Initial Survey', status: 'completed' },
                { id: 2, name: 'Follow-up Survey', status: 'in-progress' }
            ],
            deliverables: [
                'Executive Summary',
                'Detailed Analysis Report',
                'Recommendations Document'
            ]
        }
    });
});
// POST /api/projects - Create new project
router.post('/', (req, res) => {
    const { name, description, startDate, endDate, budget, panelistCount } = req.body;
    if (!name || !description || !startDate || !endDate || !budget) {
        return res.status(400).json({
            error: 'Name, description, startDate, endDate, and budget are required'
        });
    }
    res.status(201).json({
        message: 'Project created successfully',
        project: {
            id: Math.floor(Math.random() * 1000),
            name,
            description,
            status: 'planning',
            startDate,
            endDate,
            budget,
            panelistCount: panelistCount || 0
        }
    });
});
// PUT /api/projects/:id - Update project
router.put('/:id', (req, res) => {
    const { id } = req.params;
    const { name, description, status, budget, panelistCount } = req.body;
    res.json({
        message: 'Project updated successfully',
        project: {
            id: parseInt(id),
            name: name || 'Consumer Preferences Study',
            description: description || 'Understanding consumer preferences for new products',
            status: status || 'active',
            budget: budget || 50000,
            panelistCount: panelistCount || 25
        }
    });
});
// DELETE /api/projects/:id - Delete project
router.delete('/:id', (req, res) => {
    const { id } = req.params;
    res.json({
        message: `Project ${id} deleted successfully`
    });
});
// GET /api/projects/:id/panelists - Get panelists for a project
router.get('/:id/panelists', (req, res) => {
    const { id } = req.params;
    res.json({
        projectId: parseInt(id),
        panelists: [
            {
                id: 1,
                name: 'Dr. Sarah Johnson',
                email: 'sarah.johnson@example.com',
                expertise: 'Market Research',
                assignedDate: '2024-01-01',
                status: 'active'
            },
            {
                id: 2,
                name: 'Michael Chen',
                email: 'michael.chen@example.com',
                expertise: 'Consumer Behavior',
                assignedDate: '2024-01-05',
                status: 'active'
            }
        ]
    });
});
export default router;
//# sourceMappingURL=projects.js.map