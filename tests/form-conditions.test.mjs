// The conditional questionnaire: every gender and marital-status combination, and each other rule.
// Pure functions only, so it needs no database.
import assert from 'node:assert/strict';
import { describe, it } from 'node:test';
import { sampleProfile } from './helpers.mjs';

const { ALL_FIELDS, SECTIONS, biodata, validateProfile, visibleProfileFields } = await import('../lib/profile-schema.js');
const { allowedOptions, ruleHolds, withoutHidden } = await import('../lib/form-conditions.js');

const context = { countries: [{ id: 1, name: 'Pakistan' }, { id: 2, name: 'United Kingdom' }] };
const visible = (overrides) => visibleProfileFields(sampleProfile(overrides), context);
const check = (overrides) => validateProfile(sampleProfile(overrides), { context });

const MARRIED = 'Married (seeking second marriage)';
const field = (name) => ALL_FIELDS.find((item) => item.name === name);
const names = (key) => SECTIONS.find((section) => section.key === key).fields.filter((item) => item.type !== 'derived' && !item.paired).map((item) => item.name);

describe('rule engine', () => {
  it('reads each kind of rule', () => {
    const values = { a: 'Yes', n: 3, c: 1 };
    assert.equal(ruleHolds({ field: 'a', is: 'yes' }, values), true, 'text compares without case');
    assert.equal(ruleHolds({ field: 'a', in: ['No', 'Yes'] }, values), true);
    assert.equal(ruleHolds({ field: 'a', notIn: ['Yes'] }, values), false);
    assert.equal(ruleHolds({ field: 'b', notIn: ['Yes'] }, values), false, 'notIn needs an answer');
    assert.equal(ruleHolds({ field: 'b', filled: false }, values), true);
    assert.equal(ruleHolds({ field: 'n', gt: 2 }, values), true);
    assert.equal(ruleHolds({ field: 'c', country: 'Pakistan' }, values, context), true);
    assert.equal(ruleHolds({ field: 'c', country: 'Pakistan' }, { c: 2 }, context), false);
    assert.equal(ruleHolds({ field: 'c', country: 'Pakistan' }, { c: 99 }, context), true, 'an unknown country keeps the question');
    assert.equal(ruleHolds({ all: [{ field: 'a', is: 'Yes' }, { not: { field: 'n', gt: 5 } }] }, values), true);
    assert.equal(ruleHolds({ any: [{ field: 'a', is: 'No' }, { field: 'n', gt: 5 }] }, values), false);
  });

  it('every rule only looks at questions asked earlier', () => {
    const order = new Map(ALL_FIELDS.map((item, index) => [item.name, index]));
    const fieldsIn = (rule) => (!rule ? [] : rule.all || rule.any ? (rule.all ?? rule.any).flatMap(fieldsIn) : rule.not ? fieldsIn(rule.not) : [rule.field]);
    for (const item of ALL_FIELDS) {
      for (const name of fieldsIn(item.when)) {
        assert.ok(order.has(name), `${item.name} depends on unknown field ${name}`);
        assert.ok(order.get(name) < order.get(item.name), `${item.name} depends on ${name}, which comes later`);
      }
    }
  });
});

describe('the questionnaire', () => {
  it('asks the bureau’s questions, section by section', () => {
    assert.deepEqual(SECTIONS.map((section) => section.key), ['personal', 'contact', 'education', 'family', 'partner', 'documents']);
    assert.deepEqual(names('personal'), ['full_name', 'gender', 'date_of_birth', 'height_cm', 'weight', 'complexion', 'marital_status', 'children_count', 'second_wife', 'religion', 'sect', 'caste', 'nationality', 'mother_tongue', 'city', 'country_id']);
    assert.deepEqual(names('contact'), ['contact_phone', 'contact_whatsapp', 'contact_email']);
    assert.deepEqual(names('education'), ['education_level', 'degree', 'employment_status', 'job_title', 'monthly_income']);
    assert.deepEqual(names('family'), ['father_occupation', 'mother_occupation', 'brothers', 'sisters', 'married_brothers', 'married_sisters', 'family_background']);
    assert.deepEqual(names('partner'), ['pref_age_min', 'pref_height_min', 'pref_education', 'pref_caste', 'pref_sect', 'pref_country', 'pref_city', 'pref_marital_status', 'partner_demand']);
  });

  it('asks where the person lives now, city and country, without waiting for each other', () => {
    const shown = visible({ country_id: '', city: '' });
    assert.ok(shown.has('city') && shown.has('country_id'));
    assert.match(field('city').label, /currently living/);
    assert.match(field('country_id').label, /currently living/);
  });
});

describe('gender and marital status: every combination', () => {
  for (const gender of ['male', 'female']) {
    for (const status of ['Never married', 'Divorced', 'Widowed', 'Separated', MARRIED]) {
      it(`${gender}, ${status}`, () => {
        const shown = visible({ gender, marital_status: status });
        // Second-wife question: women only, never men.
        assert.equal(shown.has('second_wife'), gender === 'female');
        // Children: never asked of someone who has never married.
        assert.equal(shown.has('children_count'), status !== 'Never married');
        if (gender === 'female' && status === MARRIED) {
          assert.equal(check({ gender, marital_status: status }).errors.marital_status, 'This option does not apply to this profile');
        }
      });
    }
  }

  it('offers "Married" to men only', () => {
    const options = (gender) => allowedOptions(field('marital_status'), { gender }, context);
    assert.ok(options('male').includes(MARRIED));
    assert.ok(!options('female').includes(MARRIED));
  });

  it('shows nothing about marriage until the gender is chosen', () => {
    const shown = visible({ gender: '', marital_status: 'Divorced' });
    for (const name of ['marital_status', 'second_wife', 'children_count']) assert.equal(shown.has(name), false, name);
  });
});

describe('children', () => {
  it('the number of children is optional and dropped for someone never married', () => {
    assert.equal(check({ marital_status: 'Widowed' }).ok, true);
    assert.equal(check({ marital_status: 'Widowed', children_count: 2 }).ok, true);
    const result = check({ marital_status: 'Never married', children_count: 2 });
    assert.equal(result.ok, true);
    assert.equal(result.data.children_count, null);
  });
});

describe('education and employment', () => {
  const shownFor = (status) => visible({ employment_status: status });
  it('working: job title and income', () => {
    for (const status of ['Government job', 'Private job', 'Own business']) {
      const shown = shownFor(status);
      for (const name of ['job_title', 'monthly_income']) assert.ok(shown.has(name), `${status}: ${name}`);
    }
  });
  it('students and those not working: no job questions', () => {
    for (const status of ['Student', 'Not working']) {
      const shown = shownFor(status);
      for (const name of ['job_title', 'monthly_income']) assert.ok(!shown.has(name), `${status}: ${name}`);
    }
  });
  it('a typed employment status keeps the work questions', () => {
    assert.ok(shownFor('Government servant').has('job_title'));
  });
  it('education details only above "Below Matric"', () => {
    assert.ok(!visible({ education_level: 'Below Matric' }).has('degree'));
    assert.ok(visible({ education_level: 'Masters' }).has('degree'));
  });
});

describe('religion', () => {
  it('asks the sect for Muslims only', () => {
    assert.ok(visible({ religion: 'Islam' }).has('sect'));
    assert.ok(!visible({ religion: 'Christianity', sect: '' }).has('sect'));
  });
});

describe('family', () => {
  it('asks how many are married only when there are siblings', () => {
    const none = visible({ brothers: 0, sisters: 0 });
    for (const name of ['married_brothers', 'married_sisters']) assert.ok(!none.has(name), name);
    const some = visible({ brothers: 2, sisters: 0 });
    assert.ok(some.has('married_brothers'));
    assert.ok(!some.has('married_sisters'));
  });
  it('rejects more married siblings than siblings', () => {
    assert.ok(check({ brothers: 1, married_brothers: 2 }).errors.married_brothers);
  });
});

describe('partner requirements', () => {
  it('offers a married partner to women only', () => {
    assert.ok(allowedOptions(field('pref_marital_status'), { gender: 'female' }).includes(MARRIED));
    assert.ok(!allowedOptions(field('pref_marital_status'), { gender: 'male' }).includes(MARRIED));
  });
  it('rejects a maximum age below the minimum', () => {
    assert.ok(check({ pref_age_min: 30, pref_age_max: 25 }).errors.pref_age_max);
  });
});

describe('saved profiles', () => {
  it('a complete sample profile still passes', () => assert.equal(check({}).ok, true, JSON.stringify(check({}).errors)));

  it('questions no longer asked are left out of the form and of saving', () => {
    for (const name of ['children_details', 'occupation', 'business_details', 'residence_area', 'hobbies', 'origin_city']) {
      assert.ok(!ALL_FIELDS.some((item) => item.name === name), name);
    }
    assert.equal(SECTIONS.at(-1).key, 'documents');
  });

  it('hides stale answers on the biodata without deleting them', () => {
    const stored = { ...sampleProfile({ marital_status: 'Never married', children_details: 'Old answer', country_name: 'Pakistan' }), has_children: null, children_count: null };
    const data = biodata(stored, 'AZMB-01');
    assert.equal(data.candidate.find((row) => row.label === 'Marital status').value, 'Never married');
    assert.equal(stored.children_details, 'Old answer');
  });

  it('shows children on the biodata, from the old questions or the number alone', () => {
    const old = { ...sampleProfile({ marital_status: 'Divorced', has_children: 'Yes', children_count: 2, children_details: 'Son 8, daughter 5', country_name: 'Pakistan' }) };
    assert.equal(biodata(old, 'AZMB-01').candidate.find((row) => row.label === 'Marital status').value, 'Divorced (2 children: Son 8, daughter 5)');
    const current = { ...sampleProfile({ marital_status: 'Widowed', children_count: 1, country_name: 'Pakistan' }), has_children: null, children_details: null };
    assert.equal(biodata(current, 'AZMB-01').candidate.find((row) => row.label === 'Marital status').value, 'Widowed (1 child)');
  });

  it('withoutHidden can blank answers for a form', () => {
    const values = withoutHidden(ALL_FIELDS, sampleProfile({ marital_status: 'Never married', children_count: 2 }), context, '');
    assert.equal(values.children_count, '');
  });
});

describe('optional questions', () => {
  it('only name, gender, date of birth and marital status are required', () => {
    const minimal = validateProfile({ full_name: 'Ayesha Khan', gender: 'female', date_of_birth: '1998-04-10', marital_status: 'Never married' }, { context });
    assert.equal(minimal.ok, true, JSON.stringify(minimal.errors));
    const empty = validateProfile({}, { context });
    assert.deepEqual(Object.keys(empty.errors).sort(), ['date_of_birth', 'full_name', 'gender']);
    assert.deepEqual(ALL_FIELDS.filter((item) => item.required).map((item) => item.name), ['full_name', 'gender', 'date_of_birth', 'marital_status']);
  });
});
