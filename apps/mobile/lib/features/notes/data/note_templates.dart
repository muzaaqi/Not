enum NoteTemplateKind { blank, lecture, technicalDecision, meeting }

String buildNoteTemplateMarkdown(NoteTemplateKind kind) {
  return switch (kind) {
    NoteTemplateKind.blank => '',
    NoteTemplateKind.lecture =>
      '''
## Topic

## Key concepts
- 

## Examples and notes

## Questions to review
- [ ] 
''',
    NoteTemplateKind.technicalDecision =>
      '''
## Context

## Options considered
1. 
2. 

## Decision

## Trade-offs and follow-ups
- [ ] 
''',
    NoteTemplateKind.meeting =>
      '''
## Agenda
- 

## Discussion notes

## Action items
- [ ] 
''',
  };
}
